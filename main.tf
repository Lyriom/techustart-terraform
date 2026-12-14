# =============================================================================
# TechUStart - Servidor de desarrollo en Azure (VM Linux + Apache)
# =============================================================================

# -----------------------------------------------------------------------------
# 1. Configuración de Terraform: bloqueo de versiones
#    "~> 4.0" acepta cualquier 4.x pero NUNCA la 5.0, que podría traer cambios
#    incompatibles. El archivo .terraform.lock.hcl (se sube al repo) fija además
#    la versión exacta que se descargó.
# -----------------------------------------------------------------------------
terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

# -----------------------------------------------------------------------------
# 2. Proveedor de Azure
#    Desde azurerm 4.0 la suscripción es obligatoria. Se toma de la variable de
#    entorno ARM_SUBSCRIPTION_ID para no dejar ningún ID dentro del repo.
# -----------------------------------------------------------------------------
provider "azurerm" {
  features {}
}

locals {
  prefijo = "techustart-dev"

  etiquetas = {
    proyecto   = "TechUStart"
    entorno    = "desarrollo"
    gestionado = "terraform"
  }
}

# -----------------------------------------------------------------------------
# 3. Grupo de Recursos: contenedor lógico de todo el proyecto
# -----------------------------------------------------------------------------
resource "azurerm_resource_group" "rg" {
  name     = "rg-${local.prefijo}"
  location = var.azure_region
  tags     = local.etiquetas
}

# -----------------------------------------------------------------------------
# 4. Red básica: Red Virtual, Subred e IP Pública
# -----------------------------------------------------------------------------
resource "azurerm_virtual_network" "vnet" {
  name                = "vnet-${local.prefijo}"
  address_space       = ["10.0.0.0/16"]
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.etiquetas
}

resource "azurerm_subnet" "subnet" {
  name                 = "snet-web"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.0.1.0/24"]
}

resource "azurerm_public_ip" "pip" {
  name                = "pip-${local.prefijo}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard" # Azure retiró la SKU Basic en 2025
  tags                = local.etiquetas
}

# -----------------------------------------------------------------------------
# 5. Grupo de Seguridad de Red: SOLO el puerto 80 (HTTP) entrante
#    Todo lo demás (incluido SSH/22) queda bloqueado por la regla por defecto
#    DenyAllInBound de Azure.
# -----------------------------------------------------------------------------
resource "azurerm_network_security_group" "nsg" {
  name                = "nsg-${local.prefijo}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  security_rule {
    name                       = "permitir-http-80"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = "Internet"
    destination_address_prefix = "*"
  }

  tags = local.etiquetas
}

# -----------------------------------------------------------------------------
# 6. Interfaz de Red: une la VM con la subred y la IP pública
# -----------------------------------------------------------------------------
resource "azurerm_network_interface" "nic" {
  name                = "nic-${local.prefijo}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  ip_configuration {
    name                          = "ipconfig-principal"
    subnet_id                     = azurerm_subnet.subnet.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.pip.id
  }

  tags = local.etiquetas
}

# Aplica el NSG (puerto 80) a la tarjeta de red de la VM
resource "azurerm_network_interface_security_group_association" "nic_nsg" {
  network_interface_id      = azurerm_network_interface.nic.id
  network_security_group_id = azurerm_network_security_group.nsg.id
}

# -----------------------------------------------------------------------------
# 7. Máquina Virtual Linux (Ubuntu Server de Canonical)
# -----------------------------------------------------------------------------
resource "azurerm_linux_virtual_machine" "vm" {
  name                  = "vm-${local.prefijo}"
  resource_group_name   = azurerm_resource_group.rg.name
  location              = azurerm_resource_group.rg.location
  size                  = var.tamano_vm
  admin_username        = "azureuser"
  network_interface_ids = [azurerm_network_interface.nic.id]

  # Credenciales SSH: solo llave pública, sin contraseña
  disable_password_authentication = true

  admin_ssh_key {
    username   = "azureuser"
    public_key = file("~/.ssh/id_rsa.pub")
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  # 8. Automatización: script Bash codificado en Base64 que se ejecuta en el
  #    primer arranque e instala Apache automáticamente.
  custom_data = base64encode(<<-EOF
    #!/bin/bash
    export DEBIAN_FRONTEND=noninteractive
    sudo apt update && sudo apt install apache2 -y
    sudo systemctl enable --now apache2
    echo "<h1>TechUStart</h1><p>Servidor de desarrollo desplegado con Terraform en $(hostname)</p>" | sudo tee /var/www/html/index.html
  EOF
  )

  tags = local.etiquetas

  depends_on = [azurerm_network_interface_security_group_association.nic_nsg]
}

# -----------------------------------------------------------------------------
# 9. Output: IP pública de la VM impresa en la terminal
# -----------------------------------------------------------------------------
output "ip_publica_vm" {
  description = "Dirección IP pública asignada a la VM"
  value       = azurerm_public_ip.pip.ip_address
}

output "url_servidor_web" {
  description = "URL para abrir Apache en el navegador"
  value       = "http://${azurerm_public_ip.pip.ip_address}"
}
