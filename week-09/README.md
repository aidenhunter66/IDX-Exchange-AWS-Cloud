# Week 9 — Containers with ECS Fargate

This week I put PropertyLite in a Docker container and ran it on ECS Fargate, so there's no server to manage.

I wrote a Dockerfile, built the image and pushed it to ECR. Since my Mac is ARM and Fargate runs x86, I had to build it with `--platform linux/amd64` or the task would crash. Then I used Terraform ([main.tf](main.tf)) to make the VPC, the ECS cluster, the task definition and the service. I also added a security group that allows port 8080, because the VPC's default security group blocks everything.

Once the task was running I got its public IP and curled /health, which returned `{"status":"ok"}`.

![curl](curl-health.png)
![running task](running-task.png)
