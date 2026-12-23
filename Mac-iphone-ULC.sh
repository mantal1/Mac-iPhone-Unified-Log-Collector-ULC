#!/bin/bash
# Mac-iphone-ULC: Unified Log Collector for iOS
# License: MIT (see https://opensource.org/licenses/MIT)

echo "========== Mac-iPhone Unified Log Collector =========="
echo "This script will collect full unified logs from a connected iPhone."
echo "------------------------------------------------------"
echo "IMPORTANT:"
echo " - Run this script with sudo (sudo ./Mac-iphone-ULC.sh)."
echo " - Start BEFORE connecting the iPhone."
echo " - iPhone must be unlocked and Trusted to this computer."
echo " - Stolen Device Protection (SDP) must be DISABLED beforehand,"
echo "   otherwise the trust prompt cannot be completed."
echo " - Requires libimobiledevice (brew install libimobiledevice 
usbmuxd)."
echo " - Works on macOS only."
echo "------------------------------------------------------"

# Stop now if libimobiledevice is missing, instead of waiting for a device forever
for TOOL in idevice_id ideviceinfo; do
  if ! command -v "$TOOL" >/dev/null 2>&1; then
    echo "[!] $TOOL not found. Install it with: brew install libimobiledevice usbmuxd"
    exit 1
  fi
done

# Prompt user for case and evidence numbers
while true; do
  read -p "Enter Case #: " CASE || exit 1
  # The case number is used in file names, so it cannot contain '/'
  case "$CASE" in
    */*) echo "[!] Case # cannot contain '/'." ;;
    *) break ;;
  esac
done
while true; do
  read -p "Enter Evidence #: " EVIDENCE || exit 1
  # The evidence number is used as a folder name, so it must be a valid one
  case "$EVIDENCE" in
    ""|.|..|*/*) echo "[!] Evidence # is required and cannot contain '/'." ;;
    *) break ;;
  esac
done

# Home folder of the person running the script, also when run with sudo
USER_HOME="$HOME"
if [ -n "$SUDO_USER" ]; then
  SUDO_HOME=$(eval echo "~$SUDO_USER")
  [ -d "$SUDO_HOME" ] && USER_HOME="$SUDO_HOME"
fi

# Output path: evidence number, then a fixed ULC folder, inside Desktop/cases.
# The examiner confirms it or gives a different folder.
BASE="$USER_HOME/Desktop/cases"
while true; do
  if [ "$(basename "$BASE")" = "$EVIDENCE" ]; then
    # Already in the evidence number folder, so do not add a second one
    OUTDIR_BASE="$BASE/ULC"
  else
    OUTDIR_BASE="${BASE%/}/$EVIDENCE/ULC"
  fi
  echo "Output folder: $OUTDIR_BASE"
  echo "Press Enter to use it, or type or drag in a different folder to save under:"
  # No -r here: Terminal adds backslashes to dragged-in paths and read removes them
  read NEW_BASE || exit 1

  if [ -z "$NEW_BASE" ]; then
    # Accepted: create it and make sure files can be written there
    if mkdir -p "$OUTDIR_BASE" && TEST_FILE=$(mktemp "$OUTDIR_BASE/.write-test.XXXXXX"); then
      rm "$TEST_FILE"
      break
    fi
    echo "[!] Cannot write to that folder. Choose a different one."
    continue
  fi

  # Allow quotes around the path, and ~ for the home folder
  case "$NEW_BASE" in
    \'*\'|\"*\") NEW_BASE="${NEW_BASE:1:${#NEW_BASE}-2}" ;;
  esac
  case "$NEW_BASE" in
    "~"|"~/"*) NEW_BASE="$USER_HOME${NEW_BASE:1}" ;;
  esac
  if [ -d "$NEW_BASE" ]; then
    NEW_BASE=$(CDPATH= cd -- "$NEW_BASE" && pwd) && BASE="$NEW_BASE"
  else
    echo "[!] Folder not found: $NEW_BASE"
  fi
done

# Timestamp
DATE=$(date +%F_%H%M)

# Never overwrite an earlier run: if this timestamp is already used in the
# folder, add a number to it (-2, -3, ...)
RUN_START="$DATE"
RUN_NUM=2
while ls "$OUTDIR_BASE" | grep -qF -- "-${DATE}"; do
  DATE="${RUN_START}-${RUN_NUM}"
  RUN_NUM=$((RUN_NUM + 1))
done

# Transcript filename
LOGFILE="${CASE}-${EVIDENCE}-UnifiedLogsCollection-${DATE}.txt"

# Start transcript
echo "[*] Starting session log: $LOGFILE"
script -q "$OUTDIR_BASE/$LOGFILE" <<'EOF_SCRIPT'
EOF_SCRIPT

# Re-open log file to continue appending commands
# (uses a named pipe so the log can be closed before it is hashed)
PIPE_DIR=$(mktemp -d) && mkfifo "$PIPE_DIR/log" || exit 1
tee -a "$OUTDIR_BASE/$LOGFILE" < "$PIPE_DIR/log" &
TEE_PID=$!
exec 3>&1 4>&2 > "$PIPE_DIR/log" 2>&1
rm -r "$PIPE_DIR"

# Stop writing to the session log; later output is shown on screen only
close_log() {
  exec 1>&3 2>&4 3>&- 4>&-
  wait "$TEE_PID"
}

echo "[*] Waiting for iPhone connection..."
UDID=""

# Loop until device detected
while [ -z "$UDID" ]; do
  UDIDS=$(idevice_id -l | sort -u)
  if [ -z "$UDIDS" ]; then
    sleep 3
  elif [ "$(echo "$UDIDS" | wc -l)" -eq 1 ]; then
    UDID="$UDIDS"
  else
    # More than one device: the examiner chooses (-s reads the name without pairing)
    echo "[!] More than one device is connected:"
    NUM=0
    for ID in $UDIDS; do
      NUM=$((NUM + 1))
      echo "    $NUM) $ID  $(ideviceinfo -s -u "$ID" -k DeviceName 2>/dev/null)"
    done
    echo "Enter the number of the device to collect,"
    echo "or unplug the others and press Enter to check again:"
    if ! read -r CHOICE; then
      echo "[!] No device chosen. Exiting."
      close_log
      exit 1
    fi
    echo "[*] Entered: $CHOICE"
    case "$CHOICE" in
      ""|0*|*[!0-9]*) ;;
      *) UDID=$(echo "$UDIDS" | sed -n "${CHOICE}p") ;;
    esac
  fi
done

echo "[+] Device detected with UDID: $UDID"

# Verify trust status
echo "[*] Checking trust status..."
while ! ideviceinfo -u "$UDID" >/dev/null 2>&1; do
  echo "[!] Device is connected but not trusted."
  echo "    -> Unlock iPhone and tap 'Trust This Computer'."
  echo "    -> If trust prompt never appears, check if Stolen Device 
Protection is enabled."
  sleep 5
done

echo "[+] Device is trusted and ready."

# Record device details in the session log
echo "[*] Device details:"
for KEY in ProductType ModelNumber SerialNumber ProductVersion BuildVersion TimeZone; do
  VALUE=$(ideviceinfo -u "$UDID" -k "$KEY" 2>/dev/null)
  echo "    $KEY: ${VALUE:-Not reported by device}"
done

# Run log collect
LOGARCHIVE="$OUTDIR_BASE/iPhone-${UDID}-${DATE}.logarchive"
echo "[*] Collecting unified logs to $LOGARCHIVE (this may take several 
minutes)..."
sudo log collect --device-udid "$UDID" --output "$LOGARCHIVE"
COLLECT_STATUS=$?
WARNINGS=0

if [ ! -d "$LOGARCHIVE" ]; then
  echo "[!] logarchive not created. Exiting."
  close_log
  exit 1
fi
if [ "$COLLECT_STATUS" -ne 0 ]; then
  echo "[!] WARNING: log collect reported an error (exit code $COLLECT_STATUS). The logs may be incomplete."
  WARNINGS=$((WARNINGS + 1))
fi

# Tarball it
TARFILE="$OUTDIR_BASE/iPhone-${UDID}-${DATE}.tar"
echo "[*] Creating tarball: $TARFILE"
tar -cvf "$TARFILE" -C "$OUTDIR_BASE" "iPhone-${UDID}-${DATE}.logarchive"
TAR_STATUS=$?
if [ "$TAR_STATUS" -ne 0 ]; then
  echo "[!] WARNING: tar reported an error (exit code $TAR_STATUS). The tarball may be incomplete."
  WARNINGS=$((WARNINGS + 1))
fi

# Save a copy of the script itself
SCRIPT_COPY="$OUTDIR_BASE/${CASE}-${EVIDENCE}-Mac-iphone-ULC-${DATE}.sh"
echo "[*] Saving a copy of the script as: $SCRIPT_COPY"
cp "$0" "$SCRIPT_COPY"

# Generate MD5 hashes for each artifact
echo "[*] Generating MD5 hashes..."
HASH_TAR="$OUTDIR_BASE/${CASE}-${EVIDENCE}-Tarball-${DATE}-MD5.txt"
HASH_LOG="$OUTDIR_BASE/${CASE}-${EVIDENCE}-SessionLog-${DATE}-MD5.txt"
HASH_SCRIPT="$OUTDIR_BASE/${CASE}-${EVIDENCE}-Script-${DATE}-MD5.txt"
SUMMARY_HASH="$OUTDIR_BASE/${CASE}-${EVIDENCE}-AllArtifacts-${DATE}-MD5.txt"

md5 "$TARFILE" > "$HASH_TAR"
md5 "$SCRIPT_COPY" > "$HASH_SCRIPT"

# Close the session log before hashing it, so its MD5 matches the finished file.
# Everything after this point is shown on screen only.
echo "[*] Session log closed for hashing."
close_log
md5 "$OUTDIR_BASE/$LOGFILE" > "$HASH_LOG"

# Build summary file
echo "[*] Creating summary MD5 file: $SUMMARY_HASH"
{
  echo "MD5 Summary for Case $CASE / Evidence $EVIDENCE ($DATE)"
  echo "------------------------------------------------------"
  cat "$HASH_TAR"
  cat "$HASH_LOG"
  cat "$HASH_SCRIPT"
} > "$SUMMARY_HASH"

echo "------------------------------------------------------"
if [ "$WARNINGS" -eq 0 ]; then
  echo "[+] Unified log collection complete."
else
  echo "[!] Collection finished with $WARNINGS warning(s). Check the session log before relying on it."
fi
echo "Artifacts created in: $OUTDIR_BASE"
echo "  Session log:        $OUTDIR_BASE/$LOGFILE"
echo "  Tarball:            $TARFILE"
echo "  Script copy:        $SCRIPT_COPY"
echo "Hashes:"
echo "  $HASH_TAR"
echo "  $HASH_LOG"
echo "  $HASH_SCRIPT"
echo "Summary:"
echo "  $SUMMARY_HASH"
echo "------------------------------------------------------"
echo "Verify and preserve all files in your evidence folder."

# Exit with an error code if there were warnings
[ "$WARNINGS" -eq 0 ]
