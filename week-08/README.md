# Week 8 — Infrastructure as Code with Terraform


## terraform plan
Terraform plan just lists all of the changes it wants to make and tells you what will be added, what will be removed, and what will be changed. Kind of like a PR.

## terraform apply
Terraform apply just applies all of the changes listed in terraform plan.

## terraform destroy
Terraform destroy just gets rid of all of the active resources being used.

## Why state matters
The state file is how Terraform keeps track of what it already made. Without it Terraform wouldn't know the VPC exists and would try to make another one. It doesn't go in git because it can have secrets in it.

## Drift (Debug Lab 8.2)
Drift is when someone changes something in the console that Terraform manages. The next terraform plan catches it and wants to change it back, so changes should always go through Terraform.
