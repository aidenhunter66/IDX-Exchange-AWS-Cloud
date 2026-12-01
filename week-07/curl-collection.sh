#!/bin/bash
# Week 7 curl collection for the serverless PropertyLite read path.
# The API was torn down at the end of the week, so set API to a new URL if you redeploy it.
API=${API:-https://xv8k0qhxlj.execute-api.us-east-1.amazonaws.com}

echo "== existing listing (200)"
curl -s -w "  [HTTP %{http_code}]\n" "$API/properties/R100234"

echo "== another listing (200)"
curl -s -w "  [HTTP %{http_code}]\n" "$API/properties/R100001"

echo "== listing that doesn't exist (404)"
curl -s -w "  [HTTP %{http_code}]\n" "$API/properties/R999999"

echo "== route that doesn't exist (404 from API Gateway, Lambda never runs)"
curl -s -w "  [HTTP %{http_code}]\n" "$API/properties"
