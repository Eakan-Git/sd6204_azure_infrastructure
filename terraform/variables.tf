variable "location" {
  default = "koreacentral"
}

# resource group and cluster name; azure-pipelines.yml uses the same value
variable "name" {
  default = "sd6204"
}

# must be unique across all of Azure; if you change it, change acrName in azure-pipelines.yml too
variable "acr_name" {
  default = "sd6204msa"
}

# 2 nodes x 2 vCPU = 4 vCPU. AKS does not support B-series VMs for this node pool
variable "node_vm_size" {
  default = "Standard_D2s_v5"
}
