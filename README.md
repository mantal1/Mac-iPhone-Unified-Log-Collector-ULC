# Mac-iPhone Unified Log Collector (ULC)

This script automates the collection of **full iOS unified logs** from a Mac.
It handles the entire workflow: prompting for case/evidence numbers, waiting for device connection and trust, running `log collect`, packaging the results, saving a copy of itself, and generating MD5 hashes for integrity.

---

## Why This Matters

Unified logs provide a richer picture than sysdiagnose bundles.

This script simplifies the collection process so we don’t have to remember the various commands needed for a forensic collection of these logs in the field.

---

## Requirements

* macOS (tested on Monterey)
* Xcode command line tools installed
* [Homebrew](https://brew.sh/)
* [libimobiledevice](https://github.com/libimobiledevice/libimobiledevice) and usbmuxd

Install prerequisites:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
brew install libimobiledevice usbmuxd
```

---

## Usage

1. Download or clone this repo.

2. Make the script executable:

   ```bash
   chmod +x Mac-iphone-ULC.sh
   ```

3. In Terminal, go to the folder where you want the output, such as your case folder, and run the script from there with sudo:

   ```bash
   cd "/path/to/case folder"
   sudo /path/to/Mac-iphone-ULC.sh
   ```

4. Follow the prompts:

   * Enter Case # and Evidence #
   * Check the output folder shown: press Enter to use it, or type or drag in a different folder
   * Connect and unlock the iPhone
   * Approve the “Trust This Computer” prompt (Stolen Device Protection must be disabled)

---

## What It Does

* Checks that libimobiledevice is installed
* Waits for the device to connect and be trusted, and asks which one to use if more than one is connected
* Records the device model, serial number, iOS version and time zone in the session log
* Runs `log collect` and saves the `.logarchive`
* Packages logs into a tarball (`.tar`)
* Saves a session transcript of terminal activity, closed just before it is hashed so its MD5 matches the finished file
* Saves a copy of the script itself for reproducibility
* Generates MD5 hashes for each artifact (tarball, session log, script copy)
* Builds a summary file containing all MD5s together
* Warns, and exits with an error code, if `log collect` or `tar` reported an error

---

## Outputs

Each run saves to a `ULC` folder inside a folder named with the evidence number you enter. By default this is created in the folder you run the script from:

```
[current folder]/[Evidence#]/ULC/
```

If that folder is already named with the evidence number, `ULC` is created directly inside it.

The case number is not part of the folder path, but it is still used in the file names and the MD5 summary. Running the script again for the same evidence number adds new files to the same folder. If two runs start in the same minute, the later one gets `-2`, `-3`, and so on after the date, so nothing is overwritten.

Inside, you’ll find:

* `[Case]-[Evidence]-UnifiedLogsCollection-[date].txt` (session log)
* `iPhone-[UDID]-[date].tar` (archived unified logs)
* `[Case]-[Evidence]-Mac-iphone-ULC-[date].sh` (script copy)

Hashes:

* `[Case]-[Evidence]-SessionLog-[date]-MD5.txt`
* `[Case]-[Evidence]-Tarball-[date]-MD5.txt`
* `[Case]-[Evidence]-Script-[date]-MD5.txt`
* `[Case]-[Evidence]-AllArtifacts-[date]-MD5.txt` (summary file with all MD5s)

---

## Example Workflow

```
[*] Waiting for iPhone connection...
[+] Device detected with UDID: 00008101-0012345678901A
[*] Checking trust status...
[+] Device is trusted and ready.
[*] Collecting unified logs to .../iPhone-00008101-0012345678901A-2025-09-24.logarchive
[*] Creating tarball...
[*] Saving a copy of the script...
[*] Generating MD5 hashes...
[*] Session log closed for hashing.
[*] Creating summary MD5 file...
[+] Unified log collection complete.
```

---

## Notes

* Always run as **sudo** or the log collection will fail.
* If Stolen Device Protection (SDP) is enabled, you cannot establish trust.
* MD5 hashes are used for compatibility; if you need SHA-256, adapt the hash commands.
* The script creates a transcript (`script` command) that logs all steps for documentation.

---

## License

MIT License — see [LICENSE](https://opensource.org/licenses/MIT).
Use responsibly and in accordance with applicable law and policy.
