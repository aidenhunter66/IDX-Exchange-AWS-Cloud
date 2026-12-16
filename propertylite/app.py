import os
import boto3
from flask import Flask, jsonify, request

app = Flask(__name__)
table = boto3.resource("dynamodb", region_name="us-east-1").Table(os.environ.get("TABLE_NAME", "Properties"))

def load_properties():
    return table.scan()["Items"]

@app.route("/health")
def health():
    return jsonify(status="ok", version="1.2") #change to version 1.2 for demo

@app.route("/properties")
def list_properties():
    city = request.args.get("city")
    rows = load_properties()
    if city:
        rows = [r for r in rows if r.get("L_City", "").lower() == city.lower()]
    return jsonify(rows[:50])

@app.route("/properties/<listing_id>")
def get_property(listing_id):
    rows = load_properties()
    match = next((r for r in rows if r.get("L_ListingID") == listing_id), None)
    if not match:
        return jsonify(error="not found"), 404
    return jsonify(match)

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8080)
