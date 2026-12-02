# Week 11 — Well-Architected review

![dashboard](dashboard.png)
![alarm](alarm.png)

- **Operational Excellence:** The container's logs don't go anywhere. Fix: send them to CloudWatch Logs.
- **Security:** The task has a public IP with port 8080 open. Fix: put it in a private subnet behind an ALB.
- **Reliability:** There's only one task. Fix: run 2 tasks in 2 AZs.
- **Performance Efficiency:** The app reads the whole CSV on every request. Fix: read from DynamoDB instead.
- **Cost Optimization:** The NAT gateway was my biggest cost. Fix: only use a NAT when something actually needs it.
- **Sustainability:** The task runs 24/7 even with no traffic. Fix: scale it to 0 when it's not used.

## Cost check
My top 3 costs this week were the NAT gateway ($0.21), RDS ($0.03) and EC2 instances ($0.03), all from the Week 4–6 labs. Credits covered all of it so the bill was $0.
