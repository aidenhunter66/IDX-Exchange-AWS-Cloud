# PropertyLite — Final Architecture

Everything below is defined in [`main.tf`](main.tf) and built with `terraform apply`.

```mermaid
flowchart LR
    user([User]) --> alb[Load Balancer]

    subgraph private[Private subnets · 2 AZs]
        t1[App task<br/>us-east-1a]
        t2[App task<br/>us-east-1b]
    end

    alb --> t1
    alb --> t2
    t1 --> ddb[(DynamoDB<br/>listings)]
    t2 --> ddb

    dev([git push]) --> gha[GitHub Actions] --> ecr[(ECR image)] --> private

    private -.-> cw[CloudWatch<br/>dashboard + alarm] -.-> email([Email alert])
```

## How a request flows
1. A user hits the **ALB** in the public subnets on port 80.
2. The ALB forwards to one of **two Fargate tasks**, one per Availability Zone, in **private subnets** — tasks have no public IP, and their security group only accepts traffic from the ALB.
3. The task reads listings from **DynamoDB** using a task role that can only read that one table.

## How code ships
A push to `main` that touches `propertylite/` triggers **GitHub Actions**, which assumes an AWS role through **OIDC** (no access keys stored in GitHub), builds and pushes the image to **ECR**, and tells **ECS** to roll out new tasks.

## How it's watched
Container logs go to **CloudWatch Logs**; **Container Insights** feeds CPU metrics to the **dashboard**; the **high-cpu alarm** emails via **SNS** when CPU stays above 70%.

## How it survives failure
| Failure | What happens | Measured |
|---|---|---|
| Lose an AZ / a task | ALB routes to the surviving AZ; ECS replaces the task | 0 failed requests, ~60s back to full capacity ([`dr-drill.sh`](dr-drill.sh)) |
| Lose data | Restore DynamoDB from backup, copy lost rows back | ~250s restore, 0 data lost ([`backup-drill.sh`](backup-drill.sh)) |
