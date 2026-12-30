# WAF-aligned example

This deploys a Bastion host with settings that follow the Azure Well-Architected Framework:

- **Reliability:** the Standard SKU host and its public IP address are spread over three availability zones. The region list contains only regions with zone-redundant Bastion.
- **Security:** a network security group with the [rules that Bastion requires](https://learn.microsoft.com/azure/bastion/bastion-nsg) protects `AzureBastionSubnet`. Shareable links stay off, and Kerberos is on.
- **Operational excellence:** all Bastion logs and metrics go to a Log Analytics workspace, a `CanNotDelete` lock protects the host, and the resources have tags.

Limit the source of `AllowHttpsInbound` to your own public IP ranges where you can. Consider the Premium SKU when you need session recording or a host without a public IP address, see the Premium SKU example.

The example shows module settings. It does not prove that a complete workload meets the framework.
