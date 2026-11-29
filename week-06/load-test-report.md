# Week 6 — Load test report

## What I set up
I put PropertyLite on EC2 instances in the private subnets of training-vpc, behind an Application Load Balancer in the public subnets. An Auto Scaling group runs the instances (min 1, max 4, starts at 2) and has a target tracking policy to keep the average CPU at 50%. The instances use a launch template with the same user data idea as Week 3 ([user-data.sh](user-data.sh)).

The instances only allow port 8080 from the load balancer's security group, so the app can't be reached directly, only through the ALB. Once both instances were healthy, curling the ALB's /health and /properties gave back the same JSON as the app did on EC2 in Week 3.

## Self healing
I terminated one of the instances to act like it crashed. The ASG noticed after a minute or two and launched a replacement, and it was healthy in about 3 minutes total. The site stayed up the whole time because the ALB sent traffic to the other instance. Only one request failed, right after I killed it.

## Scaling
I launched a bastion, SSH'd through it into both instances and ran `stress-ng --cpu 2 --timeout 900` to max out the CPU. The handbook's `stress` commands don't work on Amazon Linux 2023 so I installed stress-ng in the user data instead.

![CPU spike](cpu-spike.png)

The graph is in UTC, the spike at 22:45 is 2:45 PM my time.

![Scale out activity](scale-out-activity.png)

I started the stress test at 2:44:50 PM and the first scale out happened at 2:49:18 PM, so the gap was about **4 and a half minutes**. A few minutes later CPU was still high so it scaled all the way up to 4.

One weird thing happened. Right when I started the test, the ASG actually removed an instance and went from 2 down to 1. The instances had been sitting at 0% CPU for a while before the test, so the low CPU alarm went off before the new CPU numbers came in. After that the high CPU alarm caught up and it started adding instances.

The gap is kind of slow because detailed monitoring is off, so EC2 only sends CPU data to CloudWatch every 5 minutes. Turning on detailed monitoring would make it react faster.

## Cleanup
Deleted the ASG (which terminates its instances), the load balancer, the target group, the launch template, the bastion, the NAT gateway and its Elastic IP, and the VPC.
