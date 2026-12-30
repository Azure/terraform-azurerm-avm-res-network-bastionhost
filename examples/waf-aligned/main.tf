terraform {
  required_version = ">= 1.9, < 2.0"

  required_providers {
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.12"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }
}

provider "azapi" {

}

locals {
  # The rules from https://learn.microsoft.com/azure/bastion/bastion-nsg. Bastion needs all of them.
  nsg_rules = {
    AllowHttpsInbound             = { priority = 120, direction = "Inbound", protocol = "Tcp", source = "Internet", destination = "*", ports = ["443"] }
    AllowGatewayManagerInbound    = { priority = 130, direction = "Inbound", protocol = "Tcp", source = "GatewayManager", destination = "*", ports = ["443"] }
    AllowAzureLoadBalancerInbound = { priority = 140, direction = "Inbound", protocol = "Tcp", source = "AzureLoadBalancer", destination = "*", ports = ["443"] }
    AllowBastionHostCommunication = { priority = 150, direction = "Inbound", protocol = "*", source = "VirtualNetwork", destination = "VirtualNetwork", ports = ["8080", "5701"] }
    AllowSshRdpOutbound           = { priority = 100, direction = "Outbound", protocol = "*", source = "*", destination = "VirtualNetwork", ports = ["22", "3389"] }
    AllowAzureCloudOutbound       = { priority = 110, direction = "Outbound", protocol = "Tcp", source = "*", destination = "AzureCloud", ports = ["443"] }
    AllowBastionCommunication     = { priority = 120, direction = "Outbound", protocol = "*", source = "VirtualNetwork", destination = "VirtualNetwork", ports = ["8080", "5701"] }
    AllowHttpOutbound             = { priority = 130, direction = "Outbound", protocol = "*", source = "*", destination = "Internet", ports = ["80"] }
  }
  # Regions with zone-redundant Bastion.
  regions = [
    "Canada Central", "North Europe", "South Africa North", "Australia East",
    "Central US", "Sweden Central", "Israel Central", "Korea Central",
    "East US", "UK South",
    "East US 2", "West Europe",
    "West US 2", "Norway East", "Italy North",
    "Mexico Central", "Spain Central"
  ]
  tags = {
    environment = "production"
    workload    = "remote-access"
  }
}

resource "random_integer" "region" {
  max = length(local.regions) - 1
  min = 0
}

module "naming" {
  source  = "Azure/avm-utl-naming/azure"
  version = "0.3.0"
}

data "azapi_client_config" "current" {}

resource "azapi_resource" "rg" {
  location  = element(local.regions, random_integer.region.result)
  name      = module.naming.resource_group.name_unique
  parent_id = "/subscriptions/${data.azapi_client_config.current.subscription_id}"
  type      = "Microsoft.Resources/resourceGroups@2021-04-01"
  tags      = local.tags
}

resource "azapi_resource" "log_analytics_workspace" {
  location  = azapi_resource.rg.location
  name      = module.naming.log_analytics_workspace.name_unique
  parent_id = azapi_resource.rg.id
  type      = "Microsoft.OperationalInsights/workspaces@2023-09-01"
  body = {
    properties = {
      retentionInDays = 30
      sku = {
        name = "PerGB2018"
      }
    }
  }
  response_export_values = []
  tags                   = local.tags
}

resource "azapi_resource" "nsg" {
  location  = azapi_resource.rg.location
  name      = module.naming.network_security_group.name_unique
  parent_id = azapi_resource.rg.id
  type      = "Microsoft.Network/networkSecurityGroups@2024-05-01"
  body = {
    properties = {
      securityRules = [
        for name, rule in local.nsg_rules : {
          name = name
          properties = {
            access                   = "Allow"
            destinationAddressPrefix = rule.destination
            destinationPortRanges    = rule.ports
            direction                = rule.direction
            priority                 = rule.priority
            protocol                 = rule.protocol
            sourceAddressPrefix      = rule.source
            sourcePortRange          = "*"
          }
        }
      ]
    }
  }
  response_export_values = []
  tags                   = local.tags
}

module "virtualnetwork" {
  source  = "Azure/avm-res-network-virtualnetwork/azurerm"
  version = "= 0.22.2"

  location         = azapi_resource.rg.location
  parent_id        = azapi_resource.rg.id
  address_space    = ["10.0.0.0/24"]
  enable_telemetry = var.enable_telemetry
  name             = module.naming.virtual_network.name_unique
  subnets = {
    AzureBastionSubnet = {
      name             = "AzureBastionSubnet"
      address_prefixes = ["10.0.0.0/26"]
      network_security_group = {
        id = azapi_resource.nsg.id
      }
    }
  }
  tags = local.tags
}

module "azure_bastion" {
  source = "../../"

  location  = azapi_resource.rg.location
  name      = module.naming.bastion_host.name_unique
  parent_id = azapi_resource.rg.id
  diagnostic_settings = {
    log_analytics = {
      workspace_resource_id = azapi_resource.log_analytics_workspace.id
    }
  }
  enable_telemetry = var.enable_telemetry
  ip_configuration = {
    subnet_id = module.virtualnetwork.subnets["AzureBastionSubnet"].resource_id
  }
  kerberos_enabled = true
  lock = {
    kind = "CanNotDelete"
  }
  sku   = "Standard"
  tags  = local.tags
  zones = ["1", "2", "3"]
}
