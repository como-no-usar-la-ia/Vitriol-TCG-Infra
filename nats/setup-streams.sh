#!/bin/sh
# ===========================================
# NATS JetStream Streams Setup
# ===========================================

# Use NATS_URL from environment or default to Docker internal URL (with auth)
NATS_URL="${NATS_URL:-nats://${NATS_USER:-mtcg}:${NATS_PASSWORD:-__REDACTADO_NATS_PASSWORD__}@nats:4222}"

echo "Waiting for NATS to be ready..."
sleep 2

echo ""
echo "=========================================="
echo "Creating MTCG JetStream Streams"
echo "=========================================="

# -------------------------------------------
# S_CMD - Commands Stream (WorkQueue)
# -------------------------------------------
echo ""
echo "Creating S_CMD stream (commands)..."
nats stream add S_CMD \
  --server="$NATS_URL" \
  --subjects="cmd.>" \
  --retention=work \
  --storage=file \
  --replicas=1 \
  --discard=old \
  --max-msgs=-1 \
  --max-bytes=-1 \
  --max-age=24h \
  --max-msg-size=1MB \
  --dupe-window=2m \
  --no-allow-rollup \
  --deny-delete \
  --deny-purge \
  --defaults \
  || echo "S_CMD already exists or error occurred"

# -------------------------------------------
# S_EVT - Business Events Stream
# -------------------------------------------
echo ""
echo "Creating S_EVT stream (business events)..."
nats stream add S_EVT \
  --server="$NATS_URL" \
  --subjects="evt.>" \
  --retention=limits \
  --storage=file \
  --replicas=1 \
  --discard=old \
  --max-msgs=-1 \
  --max-bytes=1GB \
  --max-age=168h \
  --max-msg-size=1MB \
  --dupe-window=2m \
  --no-allow-rollup \
  --defaults \
  || echo "S_EVT already exists or error occurred"

# -------------------------------------------
# S_SYS - System Events Stream
# -------------------------------------------
echo ""
echo "Creating S_SYS stream (system events)..."
nats stream add S_SYS \
  --server="$NATS_URL" \
  --subjects="sys.>" \
  --retention=limits \
  --storage=file \
  --replicas=1 \
  --discard=old \
  --max-msgs=-1 \
  --max-bytes=500MB \
  --max-age=168h \
  --max-msg-size=256KB \
  --dupe-window=1m \
  --no-allow-rollup \
  --defaults \
  || echo "S_SYS already exists or error occurred"

# -------------------------------------------
# S_DLQ - Dead Letter Queue Stream
# -------------------------------------------
echo ""
echo "Creating S_DLQ stream (dead letter queue)..."
nats stream add S_DLQ \
  --server="$NATS_URL" \
  --subjects="dlq.>" \
  --retention=limits \
  --storage=file \
  --replicas=1 \
  --discard=old \
  --max-msgs=-1 \
  --max-bytes=500MB \
  --max-age=720h \
  --max-msg-size=1MB \
  --dupe-window=2m \
  --defaults \
  || echo "S_DLQ already exists or error occurred"

echo ""
echo "=========================================="
echo "Verifying Stream Setup (Health Gate)"
echo "=========================================="
echo ""

# List of required streams
REQUIRED_STREAMS="S_CMD S_EVT S_SYS S_DLQ"
VERIFICATION_FAILED=0

for stream in $REQUIRED_STREAMS; do
    echo -n "Verifying $stream... "
    if nats stream info "$stream" --server="$NATS_URL" > /dev/null 2>&1; then
        echo "✓ OK"
    else
        echo "✗ FAILED"
        VERIFICATION_FAILED=1
    fi
done

echo ""

if [ $VERIFICATION_FAILED -eq 1 ]; then
    echo "=========================================="
    echo "ERROR: Stream verification failed!"
    echo "Some streams were not created properly."
    echo "=========================================="
    exit 1
fi

echo "=========================================="
echo "Stream setup complete!"
echo "All required streams verified."
echo "=========================================="
echo ""

# Show stream info
nats stream list --server="$NATS_URL"

echo ""
echo "Setup finished successfully!"
