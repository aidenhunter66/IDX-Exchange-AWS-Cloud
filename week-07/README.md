# Week 7 — Serverless PropertyLite

This week I moved PropertyLite's `/properties/<id>` lookup to API Gateway, Lambda and DynamoDB, so it doesn't need an EC2 instance running all the time.

## Request path
```
curl /properties/R100234 → API Gateway → Lambda (get-property) → DynamoDB (Properties table)
```
API Gateway has a route `GET /properties/{id}` that passes the ID to the Lambda. The Lambda looks it up in DynamoDB and sends back the listing as JSON.

I loaded a few rows into the Properties table from my cleaned Week 4 data. The Lambda's IAM role can only read from that one table ([properties-read-policy.json](properties-read-policy.json)) and write its logs.

## Debugging
The handbook's Lambda code gave me a 500 Internal Server Error. I checked the CloudWatch logs and it was `TypeError: Object of type Decimal is not JSON serializable`, because DynamoDB returns numbers as Decimals. I fixed it by adding `default=str` to json.dumps ([lambda_function.py](lambda_function.py)). I also made it return a 404 if the listing doesn't exist.

## Testing
[curl-collection.sh](curl-collection.sh) has the requests I used. A real ID like R100234 returns the listing and a fake ID returns a 404.

## SQS (Lab 7.2)
I made property-queue with a dead letter queue (property-dlq) that kicks in after 3 receives. I sent a message and got it back. I also received it 3 times without deleting it and it got moved to the DLQ, which is what's supposed to happen with a message that keeps failing.

## Cleanup
Deleted the API, Lambda, IAM role and both queues. Kept the Properties table since it's basically free and Week 12 uses it.
