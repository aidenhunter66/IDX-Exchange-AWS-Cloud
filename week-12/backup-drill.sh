#!/usr/bin/env bash
# Backup & restore drill: back up the Properties table, "lose" a listing,
# restore the backup, recover the listing, and measure how long it all took.
#
# Usage: ./backup-drill.sh [listing-id]     (default: R100234)
set -euo pipefail

LISTING="${1:-R100234}"
TABLE="Properties"
RESTORED="Properties-restored-$(date +%H%M%S)"
KEY="{\"L_ListingID\":{\"S\":\"$LISTING\"}}"
cd "$(dirname "$0")"
ALB="$(terraform output -raw alb_dns)"

ts()   { date +%H:%M:%S; }
show() { echo "   \$ curl /properties/$LISTING  ->  $(curl -s -m 5 "http://$ALB/properties/$LISTING")"; }

echo "== 1. Before: the listing exists =="
show

echo
echo "== 2. Take a backup =="
BACKUP_ARN="$(aws dynamodb create-backup --table-name "$TABLE" --backup-name "drill-$(date +%Y%m%d-%H%M%S)" \
  --query 'BackupDetails.BackupArn' --output text)"
until [ "$(aws dynamodb describe-backup --backup-arn "$BACKUP_ARN" --query 'BackupDescription.BackupDetails.BackupStatus' --output text)" = "AVAILABLE" ]; do sleep 2; done
echo "   $(ts) backup AVAILABLE: ${BACKUP_ARN##*/}"

echo
echo "== 3. Disaster: someone deletes the listing =="
aws dynamodb delete-item --table-name "$TABLE" --key "$KEY"
LOST=$(date +%s)
echo "   $(ts) deleted $LISTING"
show

echo
echo "== 4. Restore the backup into a new table ($RESTORED) =="
echo "   (DynamoDB always restores into a NEW table — it never overwrites the live one)"
aws dynamodb restore-table-from-backup --target-table-name "$RESTORED" --backup-arn "$BACKUP_ARN" >/dev/null
R_START=$(date +%s)
while [ "$(aws dynamodb describe-table --table-name "$RESTORED" --query 'Table.TableStatus' --output text)" != "ACTIVE" ]; do
  echo "   $(ts) restoring... ($(( $(date +%s) - R_START ))s)"
  sleep 20
done
R_END=$(date +%s)
echo "   $(ts) restored table is ACTIVE"

echo
echo "== 5. Copy the lost listing from the restored table back into the live one =="
ITEM="$(aws dynamodb get-item --table-name "$RESTORED" --key "$KEY" --query 'Item' --output json)"
aws dynamodb put-item --table-name "$TABLE" --item "$ITEM"
BACK=$(date +%s)
echo "   $(ts) $LISTING is back"
show

echo
echo "== 6. Clean up the temporary restored table and the backup =="
aws dynamodb delete-table --table-name "$RESTORED" >/dev/null
aws dynamodb delete-backup --backup-arn "$BACKUP_ARN" >/dev/null
echo "   deleted $RESTORED and the drill backup"

echo
echo "== Results =="
echo "Restore time (backup -> usable table): $((R_END - R_START)) seconds"
echo "Total time listing was missing:        $((BACK - LOST)) seconds"
echo "Data lost (RPO):                       0 — the backup was taken just before the deletion"
