#!/usr/bin/env bash
# DR drill: simulate losing one Availability Zone by stopping the ECS task running there,
# keep hitting the site the whole time, and measure how long full capacity takes to come back.
#
# Usage: ./dr-drill.sh [az]        (default az: us-east-1a)
set -euo pipefail

AZ="${1:-us-east-1a}"
CLUSTER="training-cluster"
SERVICE="property-api-service"
cd "$(dirname "$0")"

ALB="$(terraform output -raw alb_dns)"
TG_ARN="$(aws elbv2 describe-target-groups --names property-api-tg --query 'TargetGroups[0].TargetGroupArn' --output text)"
LOG="$(mktemp)"

healthy_count() {
  aws elbv2 describe-target-health --target-group-arn "$TG_ARN" \
    --query "length(TargetHealthDescriptions[?TargetHealth.State=='healthy'])" --output text
}

echo "== Before =="
echo "Site:            http://$ALB"
echo "Healthy tasks:   $(healthy_count)"
TASKS="$(aws ecs list-tasks --cluster "$CLUSTER" --service-name "$SERVICE" --desired-status RUNNING --query 'taskArns' --output text)"
aws ecs describe-tasks --cluster "$CLUSTER" --tasks $TASKS \
  --query 'tasks[].[availabilityZone, taskArn]' --output text | sed 's/arn:.*\//task /'

VICTIM="$(aws ecs describe-tasks --cluster "$CLUSTER" --tasks $TASKS \
  --query "tasks[?availabilityZone=='$AZ'].taskArn | [0]" --output text)"
if [ "$VICTIM" = "None" ] || [ -z "$VICTIM" ]; then
  echo "No running task in $AZ — nothing to fail. Exiting." ; exit 1
fi

# Hit the site once a second in the background and log every response code.
( while true; do
    code="$(curl -s -o /dev/null -w '%{http_code}' -m 3 "http://$ALB/health" || echo 000)"
    echo "$(date +%H:%M:%S) $code" | tee -a "$LOG"
    sleep 1
  done ) &
CURL_PID=$!
trap 'kill $CURL_PID 2>/dev/null || true; rm -f "$LOG"' EXIT
sleep 3

echo
echo "== Simulating loss of $AZ: stopping task ${VICTIM##*/} =="
START=$(date +%s)
aws ecs stop-task --cluster "$CLUSTER" --task "$VICTIM" --reason "DR drill: simulated $AZ failure" >/dev/null

# Wait for capacity to drop, then for it to come back to 2 healthy tasks.
until [ "$(healthy_count)" -lt 2 ]; do sleep 2; done
echo "   >> $(date +%H:%M:%S) healthy tasks dropped to 1 (site should still answer 200)"
until [ "$(healthy_count)" -ge 2 ]; do sleep 5; done
END=$(date +%s)
echo "   >> $(date +%H:%M:%S) healthy tasks back to 2"
sleep 2
kill $CURL_PID 2>/dev/null || true

TOTAL=$(wc -l < "$LOG" | tr -d ' ')
FAILED=$(grep -vc ' 200$' "$LOG" || true)

echo
echo "== After =="
aws ecs describe-tasks --cluster "$CLUSTER" \
  --tasks $(aws ecs list-tasks --cluster "$CLUSTER" --service-name "$SERVICE" --desired-status RUNNING --query 'taskArns' --output text) \
  --query 'tasks[].[availabilityZone, taskArn]' --output text | sed 's/arn:.*\//task /'
echo
echo "== Results =="
echo "Requests sent:              $TOTAL"
echo "Requests failed:            $FAILED"
echo "Time back to full capacity: $((END - START)) seconds"
echo "Data lost (RPO):            0 — DynamoDB is regional, not tied to one AZ"
