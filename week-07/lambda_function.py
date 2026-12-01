import json, boto3
dynamodb = boto3.resource('dynamodb')
table = dynamodb.Table('Properties')

def lambda_handler(event, context):
    listing_id = event['pathParameters']['id']
    resp = table.get_item(Key={'L_ListingID': listing_id})
    item = resp.get('Item')
    if not item:
        # same as PropertyLite's get_property route
        return {'statusCode': 404, 'body': json.dumps({'error': 'not found'})}
    return {
        'statusCode': 200,
        # DynamoDB gives numbers back as Decimal, which json.dumps can't handle,
        # so turn them into strings (same as PropertyLite returns from the CSV)
        'body': json.dumps(item, default=str)
    }
