# ACM certificate and DNS validation

`variables.tf` accepts a single hostname, existing-zone metadata (ID, name and public/private status) and tags. `main.tf` requests an RSA-2048 DNS-validated public ACM certificate, writes its validation CNAME and waits for issuance. `outputs.tf` exposes the ARN through the validation waiter so a consuming listener depends on validation. `versions.tf` declares provider requirements; the caller supplies its regional provider.

## Root example

```hcl
module "acm" {
  source = "./modules/acm"

  domain_name = var.domain_name
  hosted_zone = {
    id           = data.aws_route53_zone.application.zone_id
    name         = data.aws_route53_zone.application.name
    private_zone = data.aws_route53_zone.application.private_zone
  }
  tags = var.tags
}
```

The application root selects London, `tm.canopyops.faraazmo.co.uk` and the existing delegated `canopyops.faraazmo.co.uk` zone. A regional ALB must use a certificate in its own region. This creates a new certificate for the new hostname, not an import or mutation of the retained ClickOps certificate.

The root reads the existing zone through a data source and passes its observed metadata; Terraform does not create/delete that zone, its NS/SOA records or the Cloudflare parent delegation. Preconditions reject private zones and hostnames outside the selected zone. A valid public zone still needs working authoritative delegation and must permit ACM issuance through any applicable CAA records; those live checks are not established by mock tests.

The validation resource uses `for_each` with the input hostname as its stable key. The token/name arrive from ACM later, avoiding unknown apply-time keys. There is no wildcard or SAN support, keeping DNS ownership focused on this one hostname.

`allow_overwrite = false` protects an already existing record from silent adoption. If the exact validation CNAME already exists, inspect ownership before applying; import it deliberately only if it belongs in this state. Never overwrite/delete the previous certificate's validation records just to make an apply pass. `create_before_destroy` helps certificate replacement, but changes to names or shared validation records still require review.

Keep the validation CNAME while the certificate is in use, because ACM uses it for automated renewal. This module owns that CNAME and deletes it with the application stack; it must not be shared with a retained certificate or another active state without a reviewed ownership change. The old ClickOps hostname differs from the new tm hostname, so its certificate/DNS records are outside this configuration.

The module does not create an ALB listener, the application A alias, an HTTPS website, a private key file or an export workflow. It requests rather than imports the public certificate; TLS termination will be configured in the ALB module. No secret values or credentials are accepted as inputs.

Required inputs: `domain_name`, `hosted_zone` (object with `id`, `name`, `private_zone`). Optional: `tags`. Outputs: `certificate_arn`, `domain_name`, `validation_record_fqdns`.

This milestone adds three Terraform entries: certificate, CNAME record and validation waiter. The hosted-zone lookup is a data read, not a create. If all earlier application milestones remain unapplied, the combined expected plan is 34 additions and no changes/deletions. This is not proof of live certificate issuance.

References: [ACM DNS validation](https://docs.aws.amazon.com/acm/latest/userguide/dns-validation.html), [DNS renewal requirements](https://docs.aws.amazon.com/acm/latest/userguide/dns-renewal-validation.html).

## Offline verification

Terraform 1.17.2 / AWS provider 6.75.0 checks passed for the root wiring and all six ACM mock cases: DNS token/validated ARN, existing-record protection, private-zone rejection, unrelated-zone rejection, wildcard rejection and invalid-zone-ID rejection. The root supplies observed zone metadata; tests use a typed fictional fixture. Checks ran with networking disabled and no AWS credentials or private inputs. No certificate was requested or DNS record changed by these tests. Live issuance, delegation, CAA and endpoint TLS remain unverified.
