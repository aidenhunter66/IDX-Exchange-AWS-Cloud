# Week 10 — CI/CD with GitHub Actions

I set up a GitHub Actions pipeline ([deploy.yml](deploy.yml)) that builds the Docker image, pushes it to ECR and redeploys ECS whenever I push a change to propertylite/. To test it I changed /health to return a version number, and after the pipeline ran it returned `"version":"1.1"`.

## Why OIDC is safer than access keys
An access key saved as a GitHub secret never expires, so if it leaked someone could use it until I deleted it. With OIDC nothing is stored in GitHub. Each run gets temporary credentials that expire in about an hour, and the role only trusts my repo.

## Debugging
The first run failed with `Not authorized to perform sts:AssumeRoleWithWebIdentity`. CloudTrail showed GitHub was sending `IDX-Exchange-AWS-Cloud` because I had renamed the repo, plus the repo's ID numbers, but my trust policy still had the old name. I updated the trust policy to the new name and IDs and it worked.
