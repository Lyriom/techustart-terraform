# TechUStart · Servidor de desarrollo en Azure con Terraform

Infraestructura como código para levantar una **máquina virtual Linux (Ubuntu Server)** en Azure que instala **Apache** automáticamente al encender y queda accesible por web en el puerto 80.

## Qué se crea

```
Grupo de Recursos  rg-techustart-dev
└── Red Virtual    vnet-techustart-dev  (10.0.0.0/16)
    └── Subred     snet-web             (10.0.1.0/24)
        └── NIC    nic-techustart-dev ── IP Pública  pip-techustart-dev (Standard, estática)
            │                         └─ NSG         nsg-techustart-dev (solo TCP 80 entrante)
            └── VM vm-techustart-dev    Ubuntu 24.04 LTS · Standard_B1s · Apache vía custom_data
```

| Archivo | Contenido |
|---|---|
| `variables.tf` | `azure_region` (default `eastus`) y `tamano_vm` (default `Standard_B1s`) |
| `main.tf` | Bloque `terraform`, provider, grupo de recursos, red, NSG, NIC, VM y outputs |
| `.terraform.lock.hcl` | Versión exacta del proveedor `azurerm` (se genera con `terraform init` y **se versiona**) |

## Requisitos

- [Terraform](https://developer.hashicorp.com/terraform/install) ≥ 1.5
- [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli) con sesión iniciada (`az login`)
- Una llave SSH RSA en `~/.ssh/id_rsa.pub` (`ssh-keygen -t rsa -b 4096`)

## Uso

```bash
az login
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)

terraform init        # descarga azurerm 4.x y crea/respeta el lock file
terraform fmt         # formatea el código
terraform validate    # valida la sintaxis
terraform plan        # muestra lo que se va a crear
terraform apply       # crea la infraestructura (escribir "yes")
```

Al terminar, Terraform imprime la IP pública:

```
Outputs:
ip_publica_vm    = "20.x.x.x"
url_servidor_web = "http://20.x.x.x"
```

Abrir esa URL en el navegador (Apache tarda 1-2 minutos extra en instalarse después de que la VM arranca).

Para cambiar región o tamaño sin tocar el código (por ejemplo, si Azure responde `SkuNotAvailable` o `AllocationFailed` porque no hay capacidad en `eastus`), crear un `terraform.tfvars` local (no se versiona):

```hcl
azure_region = "westus2"
tamano_vm    = "Standard_B2ts_v2"
```

o pasar los valores en la línea de comandos:

```bash
terraform apply -var="azure_region=westus2" -var="tamano_vm=Standard_B2ts_v2"
```

Para eliminar todo y no generar costos:

```bash
terraform destroy
```

## Decisiones de seguridad y estabilidad

- **Bloqueo de versiones**: `version = "~> 4.0"` permite parches 4.x pero nunca la 5.0. Además el `.terraform.lock.hcl` versionado congela la versión exacta, así que una actualización publicada en internet no cambia lo que se instala.
- **Mínima exposición**: el NSG solo abre el puerto **80/TCP**. SSH (22) queda cerrado por la regla `DenyAllInBound` de Azure.
- **Sin contraseñas**: la VM usa únicamente llave SSH (`disable_password_authentication = true`).
- **Sin secretos en el repo**: la suscripción va por la variable de entorno `ARM_SUBSCRIPTION_ID`; el `.tfstate` y las llaves están en `.gitignore`.
- **IP Standard**: Azure retiró las IP públicas Basic en septiembre de 2025; se usa SKU Standard con asignación estática.
