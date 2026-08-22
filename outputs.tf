###############################################################################
# Identity
###############################################################################

output "id" {
  description = <<-EOT
    The Resource ID of the Static Web App
    (`.../providers/Microsoft.Web/staticSites/<name>`).

    This is what the siblings consume:
    `terraform-azurerm-static-web-app-function-app-registration` takes it as
    `static_web_app_id`, and the custom-domain and private-endpoint modules
    scope to it.

    Also the scope for role assignments and management locks. A `CanNotDelete`
    lock is worth considering, because a destroy takes the app's deployment
    credential and every preview environment with it, and a caller cannot add
    `prevent_destroy` from inside a `module` block.
  EOT
  value       = azurerm_static_web_app.this.id
}

output "name" {
  description = <<-EOT
    The name of the Static Web App. Force-new.

    Read back from the resource rather than echoed from `var.name`, so a
    difference between the two indicates a replacement is pending - and a
    replacement here means a new `default_host_name` and a new `api_key`.

    The provider constrains this name offline to `^[0-9a-zA-Z-]{1,60}$`:
    letters, digits and hyphens only, which is stricter than most Azure
    resources and refuses the underscores and dots that other services allow.
  EOT
  value       = azurerm_static_web_app.this.name
}

output "resource_group_name" {
  description = <<-EOT
    The resource group the Static Web App lives in. Force-new.

    Emitted so a composition can address the app's siblings - custom domains,
    private endpoints, the function-app registration - without re-deriving the
    group from the Resource ID.

    Note that the function-app registration builds its own Resource ID from THIS
    resource group plus the function app's NAME, not from the function app's
    resource group. Two function apps with the same name in different groups
    therefore collide on one registration ID.
  EOT
  value       = azurerm_static_web_app.this.resource_group_name
}

output "location" {
  description = <<-EOT
    The Azure region of the Static Web App, normalised by the provider.
    Force-new.

    Static Web Apps are offered in a subset of Azure regions, and the region
    also decides whether MANAGED functions are available - Microsoft documents
    bringing your own Functions app as the route for regions where they are not.
    Neither is visible to a plan.

    The region does not determine where content is served from: static content
    is globally distributed on both plans. It determines where the resource and
    its managed API live.
  EOT
  value       = azurerm_static_web_app.this.location
}

output "default_host_name" {
  description = <<-EOT
    The default hostname of the Static Web App, of the form
    `<prefix>.<partition>.azurestaticapps.net` or
    `<prefix>.azurestaticapps.net`. Computed, so it appears only after apply.

    Useful beyond linking to the site: Microsoft documents extracting the domain
    suffix from this value to work out the name of the private DNS zone a
    private endpoint needs, which is `privatelink.<suffix>`. The suffix is not
    constant across apps - a newly created app may get a different partition
    from an older one - so deriving it from this output is more reliable than
    hard-coding a zone name.

    This hostname is public whenever `public_network_access_enabled` is true,
    and it is guessable from the app's name.
  EOT
  value       = azurerm_static_web_app.this.default_host_name
}

###############################################################################
# Managed identity
###############################################################################

output "identity_principal_id" {
  description = <<-EOT
    The principal (object) ID of the app's system-assigned managed identity, or
    null when no system-assigned identity was requested.

    This is what a role assignment targets when granting the app access to Key
    Vault, Storage or a linked backend - the preferred alternative to putting a
    credential in `app_settings`.

    Computed, so it is unknown at plan time on a first apply: a configuration
    that feeds it into a role assignment cannot be fully planned in one pass.

    Note that Microsoft's plan comparison does not list managed identity as a
    Standard-only feature, so this module makes no claim that it requires the
    Standard plan.
  EOT
  value       = try(azurerm_static_web_app.this.identity[0].principal_id, null)
}

output "identity_tenant_id" {
  description = <<-EOT
    The tenant ID of the app's system-assigned managed identity, or null when
    none was requested.

    Emitted for completeness alongside `identity_principal_id`; the principal ID
    is the value a role assignment actually needs. Computed, so unknown at plan
    time on a first apply.
  EOT
  value       = try(azurerm_static_web_app.this.identity[0].tenant_id, null)
}

output "identity_type" {
  description = <<-EOT
    The configured identity type, or null when no identity was requested.

    Worth reading because ALL THREE values are legal on the pinned `~> 4.0`
    provider line - "SystemAssigned", "UserAssigned" and the combined
    "SystemAssigned, UserAssigned" - while the provider's 5.0 helper accepts
    only the first two. A configuration using the combined value works today and
    will need revisiting at that major upgrade, and this output is the cheapest
    way to find such configurations across an estate.

    Derived from the input, so it is known at plan time.
  EOT
  value       = try(var.identity.type, null)
}

###############################################################################
# Plan and what it gates
###############################################################################

output "sku_tier" {
  description = <<-EOT
    The app's hosting plan tier, as stored. Sets the API's `Sku.Tier`.

    NOT force-new: Microsoft documents moving between plans in place in both
    directions - upgrade from Free to Standard at any time, downgrade if no
    Standard-only feature is in use. So a plan change is an in-place update, and
    a downgrade with a private endpoint or password protection still attached is
    the case to watch.
  EOT
  value       = azurerm_static_web_app.this.sku_tier
}

output "sku_size" {
  description = <<-EOT
    The app's SKU size, as stored. Sets the API's `Sku.Name` - a DIFFERENT field
    from `sku_tier`, which sets `Sku.Tier`.

    They should always match. Because they are separate fields with identical
    two-member enums, a mismatched pair is accepted by the provider and by this
    module; see `sku_tier_and_size_disagree`.
  EOT
  value       = azurerm_static_web_app.this.sku_size
}

output "sku_tier_and_size_disagree" {
  description = <<-EOT
    Whether `sku_tier` and `sku_size` were set to different values.

    True is almost certainly a mistake. The two arguments map to two different
    API fields - `Sku.Tier` and `Sku.Name` - with identical two-member enums, so
    nothing in the provider prevents `Sku.Name = "Free"` alongside
    `Sku.Tier = "Standard"`.

    REPORTED RATHER THAN REFUSED, deliberately. Neither Microsoft nor the
    provider publishes what a mismatched pair does, so a `validation {}` here
    would be enforcing an inference - and a failed validation blocks
    `terraform destroy` as well as apply, which would strand anyone who already
    owns such an app. Where the behaviour is undefined rather than documented,
    reporting is the honest option.

    Derived from the inputs, so it is known at plan time and can be asserted on
    in a `check` block.
  EOT
  value       = var.sku_tier != var.sku_size
}

output "is_free_plan" {
  description = <<-EOT
    Whether the app is on the Free plan.

    True disables a specific, documented list of features rather than merely
    reducing quotas. From Microsoft's own plan comparison, the Free plan has NO
    private endpoints, NO password protection, NO bring-your-own-Functions app,
    NO custom authentication provider registrations, NO IP range restrictions,
    NO custom roles assigned by a serverless function, and NO service-level
    agreement.

    It also caps quotas lower: 3 preview environments against 10, and 10 apps
    per subscription against 100.

    Derived from `sku_tier`, so it is known at plan time - which makes it usable
    as a guard in a composition that is about to attach a private endpoint or a
    function-app registration.
  EOT
  value       = var.sku_tier == "Free"
}

output "standard_only_features_unavailable" {
  description = <<-EOT
    The list of documented Standard-plan features that are unavailable on this
    app's plan. Empty on Standard.

    Emitted as a list rather than a boolean so a composition can name the
    specific capability it needs in an assertion, and so a reader sees what the
    plan choice actually costs rather than a bare flag.

    The contents come from Microsoft's plan comparison and the individual
    feature guides, not from the provider - the provider enforces none of this,
    so every item here is an apply-time or silently-ineffective failure rather
    than something a plan will catch.

    MANAGED IDENTITY IS DELIBERATELY NOT IN THIS LIST. Microsoft's comparison
    does not name it as Standard-only, and an earlier version of this module
    claimed it was.
  EOT
  value = var.sku_tier == "Free" ? [
    "private_endpoints",
    "password_protection_basic_auth",
    "bring_your_own_functions_app",
    "custom_authentication_registrations",
    "ip_range_restrictions",
    "custom_roles_via_serverless_functions",
    "service_level_agreement",
  ] : []
}

output "preview_environment_limit" {
  description = <<-EOT
    How many preview (staging) environments this app's plan allows: 3 on Free,
    10 on Standard, per Microsoft's published quotas.

    A LIMIT, NOT A GUARANTEE, and not something Terraform can see or enforce.
    Exceeding it is a deployment-time failure in whatever pipeline creates the
    preview build, not a Terraform one.

    Note that this number is meaningless unless `preview_environments_enabled`
    is true - which this module defaults to false, diverging from the provider.

    Derived from `sku_tier`, so it is known at plan time.
  EOT
  value       = var.sku_tier == "Free" ? 3 : 10
}

###############################################################################
# Exposure
###############################################################################

output "public_network_access_enabled" {
  description = <<-EOT
    Whether the app is reachable over the public internet, as stored.

    This module defaults it to FALSE, diverging from the provider's own default
    of true, per this suite's secure-by-default convention. The consequence is
    that the empty call produces an app that needs a private endpoint before
    anyone can reach it - which is the point, but is worth knowing before
    wondering why the site does not load.

    Microsoft's private-endpoint guide is explicit: once the endpoint is in
    place the application is no longer publicly available, and the only way to
    reach it is from inside the virtual network.
  EOT
  value       = azurerm_static_web_app.this.public_network_access_enabled
}

output "unreachable_with_no_supported_remedy" {
  description = <<-EOT
    Whether this configuration leaves the app with no documented way to reach
    it: public network access disabled on the FREE plan.

    Private endpoints are the supported way to serve an app whose public access
    is off, and Microsoft lists them as unavailable on Free with a limit of one
    on Standard. IP range restrictions - the other way to narrow access - are
    Standard-only too. So true here means the app is closed to the internet and
    the documented alternatives are not available to it.

    REPORTED RATHER THAN REFUSED. What Microsoft documents is that private
    endpoints require Standard, not that this flag cannot be set on Free; the
    inference is strong but it is an inference, and a `validation {}` failure
    would block `terraform destroy` as well as apply. This module states the
    consequence and leaves the judgement to the reader.

    Derived from the inputs, so it is known at plan time.
  EOT
  value       = var.public_network_access_enabled == false && var.sku_tier == "Free"
}

output "preview_environments_enabled" {
  description = <<-EOT
    Whether preview (staging) environments are enabled, as stored.

    This module defaults it to FALSE, diverging from the provider's default of
    true. Preview environments publish additional, publicly reachable URLs built
    from pull-request or feature branches - unreleased code at a guessable
    address, outside whatever review covers the production hostname.

    When true, pair it with password protection scoped to
    "StagingEnvironments"; see `password_protection_scope`.
  EOT
  value       = azurerm_static_web_app.this.preview_environments_enabled
}

output "uses_password_protection" {
  description = <<-EOT
    Whether password protection (the provider's `basic_auth` block) is
    configured.

    Emitted as PRESENCE ONLY. The password itself is never emitted by this
    module, and the flag is wrapped in `nonsensitive()` because sensitivity is
    contagious in Terraform - any expression derived from a sensitive value is
    itself sensitive, including a bare boolean, and Terraform refuses to output
    it otherwise.

    False is not a finding on its own. Microsoft describes this feature as
    lightweight and offering a limited level of security - a single shared
    password with no identity behind it. Built-in authentication, IP
    restrictions or a private endpoint are the real controls; password
    protection's proper use is keeping preview builds out of public view.
  EOT
  value       = nonsensitive(var.basic_auth != null)
}

output "password_protection_scope" {
  description = <<-EOT
    Which environments the password protects - "StagingEnvironments",
    "AllEnvironments", or null when password protection is not configured.

    This module defaults the scope to "StagingEnvironments" when the block is
    supplied without one, which is the pairing that makes
    `preview_environments_enabled = true` safe to turn on: preview builds are
    protected, production is not put behind a shared password.

    "AllEnvironments" puts a single shared password in front of the production
    site. That is occasionally what is wanted, and it should be a deliberate
    choice rather than a default.

    Wrapped in `nonsensitive()`: the enclosing block is marked sensitive, so the
    scope string inherits that mark even though it is not itself a secret.
  EOT
  value       = nonsensitive(try(var.basic_auth.environments, null))
}

output "uses_repository_integration" {
  description = <<-EOT
    Whether the built-in build pipeline is configured - that is, whether the
    repository URL, branch and token were all supplied.

    Emitted as presence only, and wrapped in `nonsensitive()` because
    `repository_token` is a sensitive input and any expression touching it
    inherits the mark.

    FALSE IS THE RECOMMENDED SHAPE. Leaving all three null and deploying from
    your own CI/CD with the app's `api_key` removes a long-lived repository
    token from Terraform state rather than protecting it better. The token needs
    enough repository privilege to create and run the deployment workflow, so
    whoever holds it can generally alter CI definitions there - a blast radius
    no Azure role limits.

    The three arguments are mutually `RequiredWith` in the provider, a pairing
    invisible in the binary schema; this module refuses a partial set.
  EOT
  value       = nonsensitive(var.repository_url != null && var.repository_branch != null && var.repository_token != null)
}

output "app_settings_keys" {
  description = <<-EOT
    The KEYS of the configured application settings - never the values.

    Emitted so a composition or a review can see which settings exist without
    reproducing their contents in another configuration's state. Values are
    stored on the resource in plaintext and are readable by anyone with read
    access to it, so re-emitting them would copy that exposure outward for no
    benefit.

    The provider validates nothing about these keys, so a misspelled one is
    accepted and simply never read by the application - which is exactly the
    failure this list makes visible.

    Note that preview environments inherit production's settings: a value added
    for a staging build is present in production too.
  EOT
  value       = sort(keys(var.app_settings))
}

###############################################################################
# Facts that are consequential, invisible in state, and inferable from nothing
###############################################################################

output "api_key_is_read_on_every_refresh" {
  description = <<-EOT
    Always true, and it belongs in the permissions conversation rather than the
    feature list.

    The Static Web App exposes `api_key`, a computed and sensitive attribute
    that is the DEPLOYMENT CREDENTIAL for the site. Terraform reads it on every
    refresh in order to populate state, which means it is written to the state
    file in plaintext and that PLAN ACCESS IS CREDENTIAL ACCESS: anyone who can
    refresh this resource can obtain the key from state, whatever role they hold
    in Azure.

    This module deliberately does NOT emit it. Emitting it would copy the
    credential into every consuming configuration's state as well, for no
    benefit - a pipeline that needs it should read it from the same place the
    key is provisioned, not from a module output.

    The controls that matter are an encrypted, access-controlled remote backend
    that is never a local file in a repository, and treating plan rights on this
    resource as equivalent to deployment rights on the site.
  EOT
  value       = true
}

output "bring_your_own_functions_requires_standard" {
  description = <<-EOT
    Always true, and it is the prerequisite for the sibling module.

    `terraform-azurerm-static-web-app-function-app-registration` links an
    existing Functions app to this Static Web App. Microsoft's plan comparison
    lists APIs via Azure Functions as "Managed" only on the Free plan, and
    "Managed or bring your own Functions app" on Standard - so the registration
    is a Standard-plan feature.

    A SECOND RULE COMPOUNDS IT: a Static Web App accepts AT MOST ONE linked
    backend. The provider checks the app's existing backends during the
    registration's create and refuses with "already has a backend and cannot
    have another" - at APPLY, after credentials, and counting backends created
    by any means, not only by Terraform.

    So the pairing to plan for is one Standard-plan app to one function app.
    Neither rule is visible in a plan.
  EOT
  value       = true
}

output "the_plan_gates_features_and_the_provider_enforces_none_of_it" {
  description = <<-EOT
    Always true, and it is the most useful frame for this resource.

    The provider validates `sku_tier` against a two-member enum and stops there.
    It does not know that private endpoints, password protection,
    bring-your-own-Functions, custom authentication, IP restrictions, custom
    roles via functions and the SLA are all Standard-only. So a Free-plan app
    configured with `basic_auth` plans cleanly, and the feature is simply absent
    afterwards.

    That is the dangerous shape: not an error, but a security control that was
    configured, reviewed, and never took effect. Read
    `standard_only_features_unavailable` before assuming a control is live.

    The plan itself is not force-new, so the remedy is an in-place upgrade
    rather than a rebuild - but nothing prompts for it.
  EOT
  value       = true
}

output "destroying_this_takes_the_credential_and_the_hostname" {
  description = <<-EOT
    Always true. A destroy removes more than the resource record.

    It takes the app's `api_key` - so any pipeline deploying with that key stops
    working - every preview environment, and the `default_host_name`, which is
    not reserved and is not guaranteed to be reissued if the app is recreated. A
    recreated app may also land on a different domain partition, which changes
    the private DNS zone name a private endpoint needs.

    Custom domains and private endpoints attached to the app are separate
    resources with their own lifecycles; they are not cleaned up by destroying
    this one, and they must be re-pointed after any replacement.

    A caller cannot add `prevent_destroy` from inside a `module` block, because
    `lifecycle` is not valid there. A `CanNotDelete` management lock on the app
    is the available control: it makes the deletion fail rather than preventing
    a replacement being planned.
  EOT
  value       = true
}
