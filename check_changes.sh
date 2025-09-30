
#!/bin/sh

# check_changes.sh - Detect file changes and generate reports
# Usage: ./check_changes.sh <working_directory>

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

# Create CHANGE_TRACKING directory if it doesn't exist
if [ ! -d "$TRACKING_DIR" ]; then
    echo "Creating tracking directory: $TRACKING_DIR"
    mkdir -p "$TRACKING_DIR"
fi

# File names
LATEST_CHECKSUM="$TRACKING_DIR/latest_checksum"
NEW_FILES="$TRACKING_DIR/new_files"
CHANGED_FILES="$TRACKING_DIR/changed_files"
DELETED_FILES="$TRACKING_DIR/deleted_files"
UPDATED_CHECKSUM="$TRACKING_DIR/updated_checksum"
CURRENT_SCAN="$TRACKING_DIR/.current_scan.tmp"

# Check if previous results exist (indicating check was run but commit hasn't been run yet)
if [ -f "$NEW_FILES" ] && [ -f "$CHANGED_FILES" ] && [ -f "$DELETED_FILES" ] && [ -f "$UPDATED_CHECKSUM" ]; then
    echo "=== Previous Check Results Found ==="
    echo "Displaying cached results instead of running check again..."
    echo "Working directory: $WORK_DIR"
    echo "Timestamp: $(date)"
    echo ""
    
    # Calculate counts from existing files
    NEW_COUNT=$(wc -l < "$NEW_FILES")
    CHANGED_COUNT=$(wc -l < "$CHANGED_FILES")
    DELETED_COUNT=$(wc -l < "$DELETED_FILES")
    TOTAL_FILES=$(wc -l < "$UPDATED_CHECKSUM")
    
    # Display cached results
    echo "=== DETECTION RESULTS (CACHED) ==="
    echo "New files:     $NEW_COUNT"
    echo "Changed files: $CHANGED_COUNT"
    echo "Deleted files: $DELETED_COUNT"
    echo "Total files:   $TOTAL_FILES"
    echo ""
    
    if [ $NEW_COUNT -gt 0 ]; then
        echo "New files:"
        cat "$NEW_FILES" | sed 's/^/  + /'
        echo ""
    fi
    
    if [ $CHANGED_COUNT -gt 0 ]; then
        echo "Changed files:"
        cat "$CHANGED_FILES" | sed 's/^/  ~ /'
        echo ""
    fi
    
    if [ $DELETED_COUNT -gt 0 ]; then
        echo "Deleted files:"
        cat "$DELETED_FILES" | sed 's/^/  - /'
        echo ""
    fi
    
    echo "=== OUTPUT FILES (FROM PREVIOUS RUN) ==="
    echo "New files list:      $NEW_FILES"
    echo "Changed files list:  $CHANGED_FILES"
    echo "Deleted files list:  $DELETED_FILES"
    echo "Updated checksums:   $UPDATED_CHECKSUM"
    echo "Tracking directory:  $TRACKING_DIR"
    echo ""
    
    if [ $NEW_COUNT -eq 0 ] && [ $CHANGED_COUNT -eq 0 ] && [ $DELETED_COUNT -eq 0 ]; then
        echo "No changes detected."
    else
        echo "Changes detected. Run commit_changes.sh to apply updates."
    fi
    
    echo "Results displayed from cache (no new scan performed)."
    exit 0
fi

echo "=== File Change Detection ==="
echo "Working directory: $WORK_DIR"
echo "Timestamp: $(date)"
echo ""

# 1. Create latest_checksum if it doesn't exist
if [ ! -f "$LATEST_CHECKSUM" ]; then
    echo "Creating empty checksum file: $LATEST_CHECKSUM"
    touch "$LATEST_CHECKSUM"
fi

# 2. Generate current checksums for all files in working directory
echo "Scanning files in $WORK_DIR..."
find "$WORK_DIR" -type f ! -path "$TRACKING_DIR/*" -exec md5sum {} \; | sort -k2 > "$CURRENT_SCAN"

TOTAL_FILES=$(wc -l < "$CURRENT_SCAN")
echo "Found $TOTAL_FILES files"

# 3. Find new files (in current scan but not in latest_checksum) - exclude CHANGE_TRACKING
echo "Detecting new files..."
comm -23 <(cut -d' ' -f2- "$CURRENT_SCAN" | sort) <(cut -d' ' -f2- "$LATEST_CHECKSUM" | grep -v "CHANGE_TRACKING" | sort) | grep -v "CHANGE_TRACKING" > "$NEW_FILES"
NEW_COUNT=$(wc -l < "$NEW_FILES")

# 4. Find deleted files (in latest_checksum but not in current scan) - exclude CHANGE_TRACKING
echo "Detecting deleted files..."
comm -13 <(cut -d' ' -f2- "$CURRENT_SCAN" | sort) <(cut -d' ' -f2- "$LATEST_CHECKSUM" | grep -v "CHANGE_TRACKING" | sort) | grep -v "CHANGE_TRACKING" > "$DELETED_FILES"
DELETED_COUNT=$(wc -l < "$DELETED_FILES")

# 5. Find changed files (different checksums for same filename) - exclude CHANGE_TRACKING
echo "Detecting changed files..."
if [ -s "$LATEST_CHECKSUM" ]; then
    join -j 2 <(sort -k2 "$CURRENT_SCAN") <(grep -v "CHANGE_TRACKING" "$LATEST_CHECKSUM" | sort -k2) | \
    awk '$2 != $3 {print $1}' | grep -v "CHANGE_TRACKING" > "$CHANGED_FILES"
else
    touch "$CHANGED_FILES"
fi
CHANGED_COUNT=$(wc -l < "$CHANGED_FILES")

# 6. Generate updated_checksum (this is what latest_checksum should become)
echo "Generating updated checksum file..."
cp "$CURRENT_SCAN" "$UPDATED_CHECKSUM"

# 7. Display results
echo ""
echo "=== DETECTION RESULTS ==="
echo "New files:     $NEW_COUNT"
echo "Changed files: $CHANGED_COUNT"
echo "Deleted files: $DELETED_COUNT"
echo "Total files:   $TOTAL_FILES"
echo ""

if [ $NEW_COUNT -gt 0 ]; then
    echo "New files:"
    cat "$NEW_FILES" | sed 's/^/  + /'
    echo ""
fi

if [ $CHANGED_COUNT -gt 0 ]; then
    echo "Changed files:"
    cat "$CHANGED_FILES" | sed 's/^/  ~ /'
    echo ""
fi

if [ $DELETED_COUNT -gt 0 ]; then
    echo "Deleted files:"
    cat "$DELETED_FILES" | sed 's/^/  - /'
    echo ""
fi

# 8. Summary of output files
echo "=== OUTPUT FILES GENERATED ==="
echo "New files list:      $NEW_FILES"
echo "Changed files list:  $CHANGED_FILES"
echo "Deleted files list:  $DELETED_FILES"
echo "Updated checksums:   $UPDATED_CHECKSUM"
echo "Tracking directory:  $TRACKING_DIR"
echo ""

if [ $NEW_COUNT -eq 0 ] && [ $CHANGED_COUNT -eq 0 ] && [ $DELETED_COUNT -eq 0 ]; then
    echo "No changes detected."
else
    echo "Changes detected. Run commit_changes.sh to apply updates."
fi

# 9. Cleanup temporary files
rm -f "$CURRENT_SCAN"

echo "Detection complete."
