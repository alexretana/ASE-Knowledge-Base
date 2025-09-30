#!/bin/sh

# commit_changes.sh - Commit detected changes and cleanup
# Usage: ./commit_changes.sh <working_directory>

# Check arguments
if [ $# -ne 1 ]; then
    echo "Usage: $0 <working_directory>"
    exit 1
fi

WORK_DIR="$1"
TRACKING_DIR="$WORK_DIR/CHANGE_TRACKING"

# Check if directory exists
if [ ! -d "$WORK_DIR" ]; then
    echo "Error: Directory '$WORK_DIR' does not exist"
    exit 1
fi

# Check if tracking directory exists
if [ ! -d "$TRACKING_DIR" ]; then
    echo "Error: Tracking directory '$TRACKING_DIR' does not exist"
    echo "Run check_changes.sh first to create tracking directory and detect changes"
    exit 1
fi

# File names
LATEST_CHECKSUM="$TRACKING_DIR/latest_checksum"
NEW_FILES="$TRACKING_DIR/new_files"
CHANGED_FILES="$TRACKING_DIR/changed_files"
DELETED_FILES="$TRACKING_DIR/deleted_files"
UPDATED_CHECKSUM="$TRACKING_DIR/updated_checksum"

echo "=== Committing File Changes ==="
echo "Working directory: $WORK_DIR"
echo "Timestamp: $(date)"
echo ""

# 1. Check if updated_checksum exists
if [ ! -f "$UPDATED_CHECKSUM" ]; then
    echo "Error: $UPDATED_CHECKSUM not found"
    echo "Run check_changes.sh first to detect changes"
    exit 1
fi

# 2. Show what will be committed
echo "=== CHANGES TO COMMIT ==="

if [ -f "$NEW_FILES" ] && [ -s "$NEW_FILES" ]; then
    NEW_COUNT=$(wc -l < "$NEW_FILES")
    echo "New files ($NEW_COUNT):"
    cat "$NEW_FILES" | sed 's/^/  + /'
    echo ""
else
    NEW_COUNT=0
fi

if [ -f "$CHANGED_FILES" ] && [ -s "$CHANGED_FILES" ]; then
    CHANGED_COUNT=$(wc -l < "$CHANGED_FILES")
    echo "Changed files ($CHANGED_COUNT):"
    cat "$CHANGED_FILES" | sed 's/^/  ~ /'
    echo ""
else
    CHANGED_COUNT=0
fi

if [ -f "$DELETED_FILES" ] && [ -s "$DELETED_FILES" ]; then
    DELETED_COUNT=$(wc -l < "$DELETED_FILES")
    echo "Deleted files ($DELETED_COUNT):"
    cat "$DELETED_FILES" | sed 's/^/  - /'
    echo ""
else
    DELETED_COUNT=0
fi

# 3. Backup current latest_checksum
if [ -f "$LATEST_CHECKSUM" ] && [ -s "$LATEST_CHECKSUM" ]; then
    echo "Backing up current checksum file..."
    cp "$LATEST_CHECKSUM" "$LATEST_CHECKSUM.backup.$(date +%Y%m%d_%H%M%S)"
fi

# 4. Replace latest_checksum with updated_checksum
echo "Updating latest checksum file..."
cp "$UPDATED_CHECKSUM" "$LATEST_CHECKSUM"

# 5. Verify the update
if [ $? -eq 0 ]; then
    echo "Successfully updated $LATEST_CHECKSUM"
    
    # 6. Remove temporary files
    echo "Cleaning up temporary files..."
    rm -f "$NEW_FILES" "$CHANGED_FILES" "$DELETED_FILES" "$UPDATED_CHECKSUM"
    
    echo ""
    echo "=== COMMIT SUMMARY ==="
    echo "New files committed:     $NEW_COUNT"
    echo "Changed files committed: $CHANGED_COUNT"
    echo "Deleted files committed: $DELETED_COUNT"
    echo "Checksum file updated:   $LATEST_CHECKSUM"
    echo ""
    echo "Commit completed successfully."
    
else
    echo "Error: Failed to update $LATEST_CHECKSUM"
    exit 1
fi
