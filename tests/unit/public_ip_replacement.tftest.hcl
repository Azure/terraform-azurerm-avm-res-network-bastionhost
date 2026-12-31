# Every run offers its own host ID. Only a newly created host takes it, so an unchanged ID proves an
# in-place update and a new ID proves a replacement.
mock_provider "azapi" {
  mock_resource "azapi_resource" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/publicIPAddresses/pip-created"
      output = {
        properties = {
          dnsName   = "test-bastion.bastion.azure.com"
          ipAddress = "203.0.113.10"
        }
      }
    }
  }
  mock_data "azapi_resource" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/publicIPAddresses/pip-one"
      output = {
        zones = ["1", "2", "3"]
      }
    }
  }
}

mock_provider "random" {}

variables {
  enable_telemetry = false
  location         = "eastus"
  name             = "test-bastion"
  parent_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test"
  sku              = "Premium"
  ip_configuration = {
    subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test/subnets/AzureBastionSubnet"
  }
}

run "created_ip" {
  command = apply

  providers = {
    azapi  = azapi
    random = random
  }

  override_resource {
    target = azapi_resource.bastion
    values = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/bastionHosts/created_ip"
    }
  }
}

run "unrelated_change_keeps_the_host" {
  command = apply

  providers = {
    azapi  = azapi
    random = random
  }

  override_resource {
    target = azapi_resource.bastion
    values = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/bastionHosts/unrelated_change_keeps_the_host"
    }
  }

  variables {
    scale_units = 4
    tags        = { environment = "test" }
  }

  assert {
    condition     = endswith(output.resource_id, "/created_ip")
    error_message = "A change that does not touch the public IP must not replace the host."
  }
}

run "created_name_in_other_casing_replaces_the_host" {
  command = apply

  providers = {
    azapi  = azapi
    random = random
  }

  override_resource {
    target = azapi_resource.bastion
    values = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/bastionHosts/created_name_in_other_casing_replaces_the_host"
    }
  }

  variables {
    ip_configuration = {
      subnet_id              = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test/subnets/AzureBastionSubnet"
      public_ip_address_name = "PIP-test-bastion"
    }
  }

  assert {
    condition     = endswith(output.resource_id, "/created_name_in_other_casing_replaces_the_host")
    error_message = "AzAPI replaces the public IP when the casing of its name changes, so the host must be replaced too."
  }
}

run "renaming_the_created_ip_replaces_the_host" {
  command = apply

  providers = {
    azapi  = azapi
    random = random
  }

  override_resource {
    target = azapi_resource.bastion
    values = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/bastionHosts/renaming_the_created_ip_replaces_the_host"
    }
  }

  variables {
    ip_configuration = {
      subnet_id              = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test/subnets/AzureBastionSubnet"
      public_ip_address_name = "pip-renamed"
    }
  }

  assert {
    condition     = endswith(output.resource_id, "/renaming_the_created_ip_replaces_the_host")
    error_message = "Renaming the module-created public IP must replace the host."
  }
}

run "switching_to_a_supplied_ip_replaces_the_host" {
  command = apply

  providers = {
    azapi  = azapi
    random = random
  }

  override_resource {
    target = azapi_resource.bastion
    values = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/bastionHosts/switching_to_a_supplied_ip_replaces_the_host"
    }
  }

  variables {
    ip_configuration = {
      subnet_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test/subnets/AzureBastionSubnet"
      create_public_ip     = false
      public_ip_address_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/publicIPAddresses/pip-one"
    }
  }

  assert {
    condition     = endswith(output.resource_id, "/switching_to_a_supplied_ip_replaces_the_host")
    error_message = "Moving from a module-created to a supplied public IP must replace the host."
  }
}

run "supplied_ip_in_other_casing_keeps_the_host" {
  command = apply

  providers = {
    azapi  = azapi
    random = random
  }

  override_resource {
    target = azapi_resource.bastion
    values = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/bastionHosts/supplied_ip_in_other_casing_keeps_the_host"
    }
  }

  variables {
    ip_configuration = {
      subnet_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test/subnets/AzureBastionSubnet"
      create_public_ip     = false
      public_ip_address_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/TEST/providers/Microsoft.Network/publicIPAddresses/pip-one"
    }
  }

  assert {
    condition     = endswith(output.resource_id, "/switching_to_a_supplied_ip_replaces_the_host")
    error_message = "A casing-only difference in the public IP ID must not replace the host."
  }
}

run "another_supplied_ip_replaces_the_host" {
  command = apply

  providers = {
    azapi  = azapi
    random = random
  }

  override_resource {
    target = azapi_resource.bastion
    values = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/bastionHosts/another_supplied_ip_replaces_the_host"
    }
  }

  variables {
    ip_configuration = {
      subnet_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test/subnets/AzureBastionSubnet"
      create_public_ip     = false
      public_ip_address_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/publicIPAddresses/pip-two"
    }
  }

  assert {
    condition     = endswith(output.resource_id, "/another_supplied_ip_replaces_the_host")
    error_message = "Another supplied public IP must replace the host."
  }
}

run "private_only_replaces_the_host" {
  command = apply

  providers = {
    azapi  = azapi
    random = random
  }

  override_resource {
    target = azapi_resource.bastion
    values = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/bastionHosts/private_only_replaces_the_host"
    }
  }

  variables {
    private_only_enabled = true
    ip_configuration = {
      subnet_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test/subnets/AzureBastionSubnet"
      create_public_ip = false
    }
  }

  assert {
    condition     = endswith(output.resource_id, "/private_only_replaces_the_host")
    error_message = "Azure cannot convert a host to private-only in place, so it must be replaced."
  }
}

run "developer_sku_has_no_trigger" {
  command = plan

  providers = {
    azapi  = azapi
    random = random
  }

  variables {
    sku                = "Developer"
    ip_configuration   = null
    virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test"
    zones              = []
  }

  assert {
    condition     = length(terraform_data.public_ip) == 0
    error_message = "The Developer SKU has no public IP and needs no trigger."
  }
}
