# Azure Verified Module for Azure Bastion

This module provides a generic way to create and manage a Azure Bastion resource.

To use this module in your Terraform configuration, you'll need to provide values for the required variables.

## Features

The module supports the `Developer`, `Basic`, `Standard` and `Premium` SKU's for Azure Bastion.

Availability zones default to `["1", "2", "3"]`. Bastion zone support is
region-specific, even where other Azure services support zones. Set `zones = []`
for a region without zonal Bastion support, and for the Developer SKU.
Choose zones at creation time; Azure does not support changing them after
deployment. Check the current [Bastion availability-zone regions](https://learn.microsoft.com/azure/bastion/configuration-settings#availability-zones)
before deploying.

## Testing

Run `avm test unit` for provider-mocked coverage of the supported SKUs, public IP selection, feature settings, and invalid configurations. These tests do not deploy Azure resources.

## Example Usage

Here is an example of how you can use this module in your Terraform configuration:

```terraform
resource "azapi_resource" "rg" {
  type      = "Microsoft.Resources/resourceGroups@2021-04-01"
  parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000"
  name      = "rg-bastion-example"
  location  = "westeurope"
}

resource "azapi_resource" "example_public_ip" {
  type      = "Microsoft.Network/publicIPAddresses@2024-05-01"
  parent_id = azapi_resource.rg.id
  name      = "pip-bastion-example"
  location  = azapi_resource.rg.location
  body = {
    sku   = { name = "Standard" }
    zones = ["1", "2", "3"]
    properties = {
      publicIPAllocationMethod = "Static"
    }
  }
}

module "azure_bastion" {
  source = "Azure/avm-res-network-bastionhost/azurerm"

  enable_telemetry   = true
  name               = "bas-example"
  parent_id          = azapi_resource.rg.id
  location           = azapi_resource.rg.location
  copy_paste_enabled = true
  file_copy_enabled  = false
  sku                = "Standard"
  ip_configuration = {
    name                 = "my-ipconfig"
    subnet_id            = module.virtualnetwork.subnets["AzureBastionSubnet"].resource_id
    public_ip_address_id = azapi_resource.example_public_ip.id
    create_public_ip     = false
  }
  ip_connect_enabled     = true
  scale_units            = 4
  shareable_link_enabled = true
  tunneling_enabled      = true
  kerberos_enabled       = true

  tags = {
    environment = "production"
  }
}
```

> The zones on a public IP you supply yourself must match the Bastion host's
> `zones` (default `["1", "2", "3"]`). The module enforces that with a
> `lifecycle.precondition` rather than letting ARM reject the deployment.

### Changing the public IP address

Azure does not support [changing the public IP address of an existing Bastion host](https://learn.microsoft.com/azure/virtual-network/ip-services/configure-public-ip-bastion).
The module replaces the host when you rename the public IP address that it
creates, supply another `public_ip_address_id`, switch between a created and a
supplied address, or move to a private-only host. Connections through the host
are interrupted until the new host is ready. A `public_ip_address_id` that
differs only in letter case does not replace the host.

An ID that is only known after apply replaces the host, because Terraform can't
tell whether it is the same address. That is right when you replace your own
public IP address. To avoid it in other cases, pass the `id` of the public IP
address resource and not of a data source with `depends_on`.

The module compares the address with the one from the last apply. When you
upgrade from v0.11.0 or earlier, apply the upgrade first and change the public
IP address in a second apply.

## Upgrading from an AzureRM release

This module is built on `Azure/azapi`. Most existing deployments move state to
the AzAPI resources through in-module `moved` blocks. A deployment created with
v0.6.0 or earlier and `sku = "Developer"` is an exception and recreates the
Bastion host. See the breaking-change note below.

Plan the upgrade with Terraform's default refresh. Review the plan before
applying it, especially if the deployment uses the affected Developer SKU path.

One cohort cannot be carried across declaratively: a deployment created at
**v0.6.0 or earlier with `sku = "Developer"`**. Terraform allows each source
address exactly one `moved` destination, and `azurerm_bastion_host.this` had no
`count`, so its single slot is spent on the non-Developer path. Those
deployments see a destroy and recreate.

### Breaking change: `sku = "Developer"` upgraded from v0.6.0 or earlier

**Who is affected:** only a consumer whose state was created by
`Azure/avm-res-network-bastionhost/azurerm` **v0.6.0 or earlier** and who sets
`sku = "Developer"`. Every other combination upgrades in place.

**What happens:** `terraform plan` shows the Bastion host **destroyed and
recreated**, not moved. The host's public endpoint and its resource ID change,
and connectivity is interrupted for the duration of the recreate.

**Why it cannot be fixed here:** Terraform permits each `moved` *source* address
exactly one destination. `azurerm_bastion_host.this` in v0.6.0 has no `count`,
so it is a single instance with a single move slot. This release has two
mutually exclusive writers: `azapi_resource.bastion[0]` and
`azapi_resource.bastion_developer[0]`. The slot is allocated to
`azapi_resource.bastion[0]`, the non-Developer path. A second `moved` block from the same source is a
static plan-time error (`Ambiguous move statements`), not a runtime choice, so
both cohorts cannot be served. `terraform state mv` is not an escape either: it
refuses to move state between different resource types.

**This break is inherited, not introduced.** Upstream v0.7.0 already replaced
`azurerm_bastion_host` with `azapi_resource` and shipped **no** `moved` blocks at
all, so this path was already broken in 2025 and no declarative move can reclaim
it. This release repairs three of the four cohorts; it cannot repair the fourth.

**What to do:** for a Developer deployment still on v0.6.0 or earlier, plan for
the recreate during a maintenance window. Upgrading through v0.7.0 to v0.9.0
first is not a documented way to avoid it, and that staged route has not been
validated here.

Developer deployments **already on v0.7.0 through v0.9.0** retain the upstream
`azapi_resource.bastion_developer[0]` address and can upgrade to this release
in place without a Bastion state move. This does not establish a safe staged
upgrade from v0.6.0 or earlier.

### `hashicorp/azurerm` is no longer required at all

This module is AzAPI-only, in its own code **and** in its dependency graph.
`terraform init` installs `Azure/azapi`, `azure/modtm` and `hashicorp/random`
and nothing else; `hashicorp/azurerm` does not appear in `.terraform.lock.hcl`.

The last AzureRM dependency was `module.public_ip_address`
(`Azure/avm-res-network-publicipaddress/azurerm`), which carried
`azurerm >= 3.116, < 5.0` in its own `required_providers`. Its AzAPI version is
AzAPI-only, so that requirement is gone and with it the widened floor that
earlier notes described.

Two consequences for a consumer:

- **You may delete `provider "azurerm" { features {} }` from your root
  configuration**, if it was there only for this module. It is no longer needed
  even when this module creates a public IP.
- **The public IP module's own input changed.** The AzAPI version deleted
  `resource_group_name` and replaced it with a required `parent_id` taking the
  fully-qualified resource-group ID. This module absorbs that internally. It
  forwards its own `var.parent_id`, so nothing in *your* configuration changes.


### Role assignments

- **`skip_service_principal_aad_check`** has no ARM request member. When it is `true` and `principal_type` is unset, the module sends `principalType = "ServicePrincipal"`, as AzureRM did. An explicit `principal_type` wins. `var.retry` retries `PrincipalNotFound` by default.
- **Replacement.** ARM rejects an in-place change to the principal, the role definition or the delegated identity of a role assignment. Changing `principal_id`, `role_definition_id_or_name` or `delegated_managed_identity_resource_id` under an existing key replaces the assignment with a new derived GUID, and the replacement is decided at plan time even when one of these values is only known after apply. A value that is only known after apply therefore replaces the assignment, even if it ends up unchanged. Writing the same role as an ID instead of its name, or the reverse, counts as a change. Terraform deletes the old assignment first, so access is briefly missing. An assignment adopted from AzureRM keeps its GUID on an unchanged upgrade. A `name` that you set is reused by a replacement.
- **Two scopes.** With a module-created public IP, each role assignment is written on the Bastion host and on the public IP. Role assignment names must be unique across scopes, so the public IP copy uses a different GUID, derived from the pinned name (or the principal and role) and the public IP.
- **Role names** are matched case-insensitively at the resource group of the Bastion host, so resource-group custom roles resolve and a name AzureRM accepted, such as `monitoring reader`, still resolves. A name that does not resolve fails the plan.

## Local regression tests

Run the provider-mocked Terraform suite with `avm test unit`, then run
`pwsh -File tests/unit/check_public_ip_controls.ps1` from the module root.
The second command checks rendered child resource types, retries and timeouts,
plus the explicit binding for the write-only child ignore-path input.

The override fixture uses fresh state because the pinned child's create writer
retains its original configuration after creation. These checks do not prove
live state moves, Azure drift behavior, or a staged Developer upgrade.

`terraform test -test-directory=tests/offline` plans the role assignments with the real
AzAPI provider, with no Azure authentication, to check that a changed principal, role or
delegated identity replaces an assignment with a new GUID.

For an owned-Public-IP live convergence check, save two consecutive refreshed
plans after apply and export each with `terraform show -json`. Run
`tests/unit/check_bastion_convergence.ps1 -PlanPaths @("replan-1.json", "replan-2.json")`
in PowerShell. It requires a Bastion host and its owned Public IP in each plan,
and rejects any pending resource or output action, including an output-only
Public IP update. Provider mocks do not exercise AzAPI's custom output planning.

## AVM Versioning Notice

Major version Zero (0.y.z) is for initial development. Anything MAY change at any time. The module SHOULD NOT be considered stable till at least it is major version one (1.0.0) or greater. Changes will always be via new versions being published and no changes will be made to existing published versions. For more details please go to <https://semver.org/>
