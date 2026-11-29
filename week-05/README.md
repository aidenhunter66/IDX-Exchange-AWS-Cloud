# Week 5 — VPC, bastion host and NAT

![VPC diagram](vpc-diagram.png)

## What I built
I used the "VPC and more" wizard to make training-vpc with the CIDR 10.0.0.0/16. It has 2 AZs (us-east-1a and us-east-1b), and each AZ has one public subnet and one private subnet:

| Subnet | CIDR | Route table sends 0.0.0.0/0 to |
|---|---|---|
| training-subnet-public1-us-east-1a | 10.0.0.0/20 | internet gateway |
| training-subnet-public2-us-east-1b | 10.0.16.0/20 | internet gateway |
| training-subnet-private1-us-east-1a | 10.0.128.0/20 | NAT gateway |
| training-subnet-private2-us-east-1b | 10.0.144.0/20 | NAT gateway |

The only thing that makes a subnet "public" is that its route table has a route to the internet gateway. The private subnets don't have that route, their internet traffic goes to the NAT gateway instead.

For the NAT gateway the console had a new option between Regional and Zonal. I picked Zonal in 1 AZ because that's the normal NAT gateway the handbook is based on and it's the cheapest. It sits in public1 (us-east-1a) with an Elastic IP, and both private route tables point to it.

Then I launched two t3.micro instances:
- **bastion** in public1, with a public IP. Its security group (bastion-sg) only allows SSH from my IP.
- **private-01** in private1, with no public IP at all. Its security group (private-sg) only allows SSH from bastion-sg, not from any IP address.

## Traffic path: my laptop to the private instance
1. I run `ssh -A -i ~/.ssh/training-key.pem ec2-user@<bastion-public-ip>` on my laptop. The traffic goes over the internet to AWS.
2. It comes into the VPC through the internet gateway, which translates the bastion's public IP to its private IP (10.0.4.34).
3. bastion-sg checks the traffic. It's port 22 from my IP so it's allowed in, and I get a shell on the bastion.
4. From the bastion I run `ssh ec2-user@10.0.134.115`. This never leaves the VPC. Every route table has a "local" route for 10.0.0.0/16, so the traffic goes straight from the public subnet to the private subnet.
5. private-sg checks it. The source is an instance in bastion-sg, so it's allowed, and I'm on private-01.

Going in the other direction doesn't work. private-01 has no public IP and its subnet has no route from the internet gateway, so there is nothing on the internet that can start a connection to it. Even if there was, private-sg would block anything that isn't the bastion.

## Traffic path: private instance out to the internet
private-01 can still reach the internet for things like updates, it just can't be reached from the internet. When I ran `curl -sI https://aws.amazon.com` on it, the traffic went:

private-01 → private route table (0.0.0.0/0 → NAT) → NAT gateway in public1 → internet gateway → internet

The NAT swaps the private IP for its own Elastic IP, so the website only sees the NAT. It returned `HTTP/2 200`, so the NAT was working.

![SSH through the bastion and curl from the private instance](bastion-ssh.png)

## Things that tripped me up
- **Auto-assign public IP is off on the wizard's public subnets.** Being in a public subnet isn't enough, I had to turn on auto-assign public IP when launching the bastion or it would have had no way to be reached.
- **Launch wizard defaults SSH to Anywhere (0.0.0.0/0).** I changed it to My IP. For a bastion that matters a lot since it's the one way into the VPC.
- **Agent forwarding needs `ssh-add` first.** `ssh -A` only forwards keys that are loaded in the SSH agent, so I ran `ssh-add ~/.ssh/training-key.pem` before connecting. This way the .pem never gets copied onto the bastion, if the bastion got hacked my key wouldn't be sitting on it.
- **Security group as the source.** For private-sg I picked bastion-sg as the source instead of an IP. That way it still works if the bastion's IP changes or I add another bastion later.

## Cleanup
- Terminated bastion and private-01
- Deleted the NAT gateway and waited for it to finish, then released its Elastic IP. NAT gateways aren't free (around $0.045/hr) so this was the most important one
- Deleted training-vpc, which also got rid of the subnets, route tables, internet gateway, S3 endpoint and security groups
