# SCOPE — terraform-azurerm-static-web-app

## Design intent
Manages a single Azure Static Web App as a standalone unit. The keystone `azurerm_static_web_app` is named
`this`; its optional `identity` and `basic_auth` blocks are rendered inline. Secure by default: the empty
call yields a hardened, private, Standard-tier app, and every relaxation (public access, the Free tier,
preview environments, basic authentication) is an explicit caller opt-in. Custom domains and function-app
registrations are separate concerns owned by their own sibling modules and wired to this app's `id`.

## In scope
- `azurerm_static_web_app` — keystone `this` (single), including its inline `identity` and `basic_auth`
  blocks.

## Out of scope / consumed by id
- The resource group (consumed via `resource_group_name`; this module does not create it).
- Custom domains — owned by `terraform-azurerm-static-web-app-custom-domain`; wire it to this app's `id` and
  point its CNAME at `default_host_name`.
- Function-app (linked backend) registrations — owned by
  `terraform-azurerm-static-web-app-function-app-registration`; wire it to this app's `id`.
- Private connectivity — compose `terraform-azurerm-private-endpoint` / `terraform-azurerm-private-dns-zone`
  against this app's `id` (Standard tier).
- Diagnostic settings — compose `terraform-azurerm-monitor-diagnostic-setting` against this app's `id`.
- RBAC role assignments — compose `terraform-azurerm-role-assignments` at this app's scope, using
  `identity_principal_id` as the principal where the app authenticates with its managed identity.

## Consumes
| Input | Type | From |
|---|---|---|
| `resource_group_name` | `string` | `terraform-azurerm-resource-group` output `name` |
| `location` | `string` | caller / resource group `location` |

## 🔑 Required Azure RBAC Roles / Permissions
- **Website Contributor** on the target resource group (create/update/delete the Static Web App), **or** a
  custom role granting `Microsoft.Web/staticSites/*` scoped to the resource group.
- When assigning a **user-assigned** identity, the caller also needs
  `Microsoft.ManagedIdentity/userAssignedIdentities/*/assign/action` on those identities.

## Azure Prerequisites
- An existing resource group in a supported US Azure region (Static Web Apps are offered in a subset of
  regions).
- The `Microsoft.Web` resource provider registered on the target subscription.
- For a private app (`public_network_access_enabled = false`) or managed identity or basic authentication,
  the **Standard** tier — these are not available on the Free tier.
- The caller configures the `provider "azurerm" { features {} }` block, auth, and subscription; the module
  declares none of these.

## Emits
| Output | Description | Consumed by |
|---|---|---|
| `id` | `azurerm_static_web_app` Resource ID (first) | custom-domain, function-registration, private-endpoint, diagnostics, role-assignments |
| `name` | `azurerm_static_web_app` name | tagging / diagnostics |
| `location` | Azure region, in the canonical form Azure uses. | compositions placing dependent resources |
| `default_host_name` | Default host name (`<name>.azurestaticapps.net`) | custom-domain CNAME target, site URL |
| `identity_principal_id` | System-assigned identity principal ID (null when no identity) | role-assignments |
| `identity_tenant_id` | System-assigned identity tenant ID (null when no identity) | reference |

> No plaintext secret is emitted. The computed `api_key` (used by CI/CD to publish content) and the input
> `repository_token` are deliberately **not** exposed as outputs; retrieve the `api_key` out of band when a
> pipeline needs it.

## Provider gotchas
- `name`, `resource_group_name`, and `location` are force-new — changing any one replaces the app.
- `sku_tier` and `sku_size` must be set to the same value (`Free` or `Standard`); they can be changed in
  place. This module defaults both to `Standard`.
- **The plan gates features and the provider enforces none of it.** Per Microsoft's plan comparison, the
  Standard plan is required for private endpoints, password protection (`basic_auth`),
  bring-your-own-Functions, custom authentication registrations, IP range restrictions, custom roles via
  serverless functions, and the SLA. `sku_tier` is validated against a two-member enum and nothing else, so a
  Free-plan app configured with a Standard-only feature applies cleanly and the feature is simply absent.
- **`Free` with `public_network_access_enabled = false` is REPORTED, NOT REJECTED.** Private endpoints and IP
  range restrictions are both Standard-only, so such an app has no documented route to it - but what Microsoft
  documents is that private endpoints require Standard, not that the flag cannot be set on Free. An earlier
  version of this document said the combination was rejected; nothing has ever rejected it.
- **`sku_tier` and `sku_size` are two different API fields** (`Sku.Tier` and `Sku.Name`) with identical
  two-member enums, so a mismatch is accepted by the provider and by this module, then reported through the
  `sku_tier_and_size_disagree` output.
- **`name` is constrained offline** to `^[0-9a-zA-Z-]{1,60}$` - letters, digits and hyphens only, so
  underscores and dots are refused at `terraform validate`.
- **`basic_auth.password` carries five schema rules**, and the symbol must come from a fixed set that excludes
  hyphens and underscores - the usual way a generated passphrase is refused.
- **The three repository arguments are mutually `RequiredWith`** - all three or none, a pairing invisible in
  the binary provider schema.
- **`api_key` is computed, sensitive, and read on every refresh**, so plan access is credential access. This
  module does not emit it.
- **Password protection (`basic_auth`) is a Standard-plan capability** - Microsoft's prerequisite for the
  feature is an existing app on the Standard plan. **Managed identity is NOT**: Microsoft's plan comparison
  does not name it, and an earlier version of this document claimed it was.
- **`identity.type` accepts all three values on the pinned `~> 4.0` line**, including the combined
  `SystemAssigned, UserAssigned`. The provider swaps helpers under `!features.FivePointOh()` and the 5.0
  helper drops the combined value, so such a configuration needs revisiting at that upgrade.
- When content is published from a pipeline using the computed `api_key`, Azure updates `repository_branch`
  and `repository_url` server-side and `repository_token` cannot be set that way; use a `lifecycle`
  `ignore_changes` on those repository fields - **which a caller of this module cannot do**, because
  `lifecycle` is not valid inside a `module` block. The workable shape is to leave all three repository
  arguments null and deploy from your own CI/CD with the `api_key`, removing the drift rather than
  suppressing it.
- The provider will not initialize without a caller-side `features {}` block; that is expected and belongs to
  the root module, not here.
- All argument names, block shapes, and force-new behavior above are confirmed against the live provider
  schema — never guessed.

## Design decisions
- Per this module suite's single-primary-resource convention, the keystone is named `this` and this module
  owns only the Static Web App itself; custom domains and function-app registrations are separate,
  independently versioned sibling modules wired by `id`.
- Per this suite's secure-by-default convention, the empty call produces a private, Standard-tier app with
  preview environments and basic authentication off; each relaxation is an explicit caller opt-out. The
  module diverges from the provider's own `public_network_access_enabled = true` and
  `preview_environments_enabled = true` defaults to the locked-down values.
- Cross-cutting concerns (custom domains, linked backends, private endpoints, diagnostics, RBAC) are
  deliberately left to sibling modules and consumed by `id`, keeping this module composable.
- These are this module suite's conventions; all argument facts are confirmed against the live provider
  schema.
