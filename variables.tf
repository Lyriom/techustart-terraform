# =============================================================================
# TechUStart - Variables del proyecto
# =============================================================================

variable "azure_region" {
  description = "Región de Azure donde se crean todos los recursos"
  type        = string
  default     = "eastus" # Este de EE. UU.
}

variable "tamano_vm" {
  description = "Tamaño (SKU) de la máquina virtual Linux"
  type        = string
  default     = "Standard_B1s" # Tamaño económico / capa gratuita
}
