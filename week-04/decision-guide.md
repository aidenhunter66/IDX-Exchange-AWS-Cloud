# Week 4 — Storage decision guide

| Service | What it is | Use this when... |
|---|---|---|
| S3 | Object storage. You put files in a bucket and get them back by their name | you need to store files like backups, images, logs or exports that people or apps need to grab from anywhere |
| EBS | A hard drive that attaches to one EC2 instance | an EC2 instance needs its own disk, for the operating system or for an app that saves files locally |
| EFS | A network drive that a bunch of EC2 instances can use at once | more than one server needs to read and write the same files |
| RDS | A managed SQL database (MySQL, PostgreSQL, etc) | your data has a set structure with tables that relate to each other and you need real SQL like joins and GROUP BY |
| DynamoDB | A managed NoSQL key-value database | you mostly look things up by a key, you need it to be fast no matter how big it gets, and you don't need complicated queries |

## How I decide
The first thing I ask is if I'm storing files or data. If it's whole files it goes in S3, unless a server needs it as an actual disk, then it's EBS or EFS. If it's records I want to query then it's RDS or DynamoDB.

EBS vs EFS was confusing at first but it's pretty simple. EBS is one disk for one server, EFS is one drive that a lot of servers share.

For RDS vs DynamoDB, I use RDS when I need SQL, like the GROUP BY city query I ran on rets_property in Lab 4.2. DynamoDB is better when I just need to grab one item by its key, like the get-item on R100234 in Lab 4.3.

## Where I used each one
- S3: my-training-bucket-aiden from Lab 4.1, with the archive-after-30-days lifecycle rule
- EBS: the root drive on my EC2 instances, and the snapshot I took in Week 3
- RDS: training-db, which has the cleaned rets_property data from Lab 4.2
- DynamoDB: the Properties table from Lab 4.3, Week 7's Lambda will read from this
- EFS: didn't use it this week, but it would make sense once there are multiple instances behind a load balancer in Week 6 that need the same files
