# Ubuntu VM with Vagrant + VMware

Run all commands in PowerShell from this folder.

## Files in this folder

| File | What it does |
|---|---|
| `Vagrantfile` | Describes the VM: box (base image), CPU, memory, disk, network, and which scripts run after boot. |
| `setup.sh` | First provisioning script. Sets a static IP (`192.168.10.200`) on the second network card and installs and enables SSH. |
| `setup-docker.sh` | Second provisioning script. Installs Docker. It runs after `setup.sh`. |
| `increase-disk-size.sh` | Run only on request, after you enlarge the disk. Grows the partition and filesystem inside the VM to use the new space. |

## Prerequisites (once)

1. Install VMware Workstation (Windows) or Fusion (Mac).
2. Install Vagrant.
3. Install the Vagrant VMware Utility. It lets Vagrant control VMware.
4. Install the Vagrant plugin:
   ```powershell
   vagrant plugin install vagrant-vmware-desktop
   ```

## 1. Create a new VM

```powershell
vagrant up --provider=vmware_desktop
```

What happens:
1. Vagrant downloads the box `bento/ubuntu-26.04` (first time only).
2. It creates the VM with the disk size, CPU and memory from the `Vagrantfile`.
3. It boots the VM and runs `setup.sh`, then `setup-docker.sh`.

Log in:
```powershell
vagrant ssh
```
Or use `ssh vagrant@192.168.10.200` once `setup.sh` has set the static IP.

## 2. Start over from scratch

```powershell
vagrant destroy -f
vagrant up --provider=vmware_desktop
```

- `destroy -f` deletes the VM and everything inside it. `-f` skips the confirmation prompt.
- `up` then builds a fresh VM.

## 3. Update an existing VM

| Goal | Command | What it does |
|---|---|---|
| Re-run `setup.sh` and `setup-docker.sh` | `vagrant provision` | Runs the scripts again on the running VM. The scripts must be safe to run twice. |
| Apply changed CPU, memory or network settings | `vagrant reload` | Restarts the VM and re-reads the `Vagrantfile`. |
| Both of the above | `vagrant reload --provision` | Restarts, then re-runs the scripts. |
| Start a stopped VM and run the scripts | `vagrant up --provision` | Boots the VM and provisions it. |
| Stop the VM | `vagrant halt` | Shuts the VM down and keeps its data. |
| Check the state | `vagrant status` | Shows whether the VM is running. |

If `vagrant up` hangs or fails while `setup.sh` runs, that is usually the network change dropping Vagrant's SSH connection. Run `vagrant reload` to recover.

## 4. Increase the disk size

Growing a disk is two jobs: enlarge the virtual disk on the host, then grow the partition and filesystem inside the VM. Vagrant only does the first job. The second is always done by `increase-disk-size.sh`.

### Option 1: Change the size in the `Vagrantfile` (simplest)

1. Edit the size in the `Vagrantfile`, for example from `"50GB"` to `"100GB"`:
   ```ruby
   config.vm.disk :disk, size: "100GB", primary: true
   ```
2. Apply it. The VMware provider only applies disk changes on a reload:
   ```powershell
   vagrant reload
   ```
3. Grow the partition and filesystem inside the VM (Step B below):
   ```powershell
   vagrant provision --provision-with resize-disk
   vagrant ssh -c "df -h /"
   ```

Notes:
- Vagrant can only make a disk bigger. Setting a smaller size does not shrink it.
- Vagrant's VMware disk resize can fail on some boxes (for example NVMe disks) or with snapshots present. If `vagrant reload` errors on the disk, use Option 2.
- Without step 3, the `Vagrantfile` change enlarges the disk but `df -h /` still shows the old size.

### Option 2: Grow the disk manually with VMware

Use this if Option 1 fails. Step A enlarges the disk, Step B grows the partition and filesystem.

### Step A: Grow the virtual disk (host)

1. Shut the VM down:
   ```powershell
   vagrant halt
   ```
2. Delete any VMware snapshots. VMware can't expand a disk that has snapshots.
3. Expand the disk with one of these:
   - In the VMware GUI: Settings > Hard Disk > Expand.
   - From the command line (change the path to your `.vmdk`):
     ```powershell
     & "C:\Program Files (x86)\VMware\VMware Workstation\vmware-vdiskmanager.exe" -x 100GB "C:\path\to\disk.vmdk"
     ```
     `-x` sets the new total size, not the amount to add.
4. Update `config.vm.disk ... size:` in the `Vagrantfile` to the same value, so the file matches reality.
5. Start the VM and log in:
   ```powershell
   vagrant up
   vagrant ssh
   ```

At this point the disk is bigger, but the partition and filesystem inside the VM are still the old size.

### Step B (recommended): Run `increase-disk-size.sh`

The script does everything in the manual Step B below. It detects whether `/` is plain ext4/xfs or LVM, grows the partition, grows the filesystem, and prints `df -h /` before and after. It is safe to run twice: if there is nothing to grow, it changes nothing.

The `Vagrantfile` has a provisioner named `resize-disk` that runs the script. It is set to `run: "never"`, so it does not run on a normal `vagrant up` or `vagrant provision`. Run it by name:

```powershell
vagrant up
vagrant provision --provision-with resize-disk
```

- `vagrant up` starts the VM (skip it if the VM is already running).
- `--provision-with resize-disk` runs only this script and skips `setup.sh` and `setup-docker.sh`.

Other ways to run it:

```powershell
# Run it through SSH in one command, without the provisioner
vagrant ssh -c "sudo bash /vagrant/increase-disk-size.sh"

# Or run it by hand inside the VM
vagrant ssh
sudo bash /vagrant/increase-disk-size.sh
```

`/vagrant` is the synced folder that maps to this project folder. If it is not mounted, use `vagrant provision --provision-with resize-disk` instead, which uploads the script itself.

Complete flow after you enlarge the disk:

```powershell
vagrant halt                                    # shut down
# enlarge the disk (Step A), update size in the Vagrantfile
vagrant up                                      # start
vagrant provision --provision-with resize-disk  # grow partition + filesystem
vagrant ssh -c "df -h /"                        # confirm the new size
```

### Step B (manual alternative): Grow the partition and filesystem inside the VM

Use this only if you don't want to run the script.

1. Find the disk and partition names:
   ```bash
   lsblk
   ```
   Look for the disk (for example `sda`) and the partition that holds `/` (for example `sda3`). The commands below use `sda` and `sda3`; replace them with yours.
2. Install `growpart`:
   ```bash
   sudo apt-get install -y cloud-guest-utils
   ```
3. Grow the partition to fill the disk:
   ```bash
   sudo growpart /dev/sda 3
   ```
   There is a space between the disk (`/dev/sda`) and the partition number (`3`).
4. Grow the filesystem. Choose one, depending on your layout (`lsblk` shows `lvm` if you use LVM):

   **Plain ext4 partition:**
   ```bash
   sudo resize2fs /dev/sda3
   ```
   This stretches the ext4 filesystem to fill the partition.

   **LVM** (the Ubuntu server default):
   ```bash
   sudo pvresize /dev/sda3
   sudo lvextend -r -l +100%FREE /dev/ubuntu-vg/ubuntu-lv
   ```
   - `pvresize` tells LVM the physical volume is bigger.
   - `lvextend -l +100%FREE` gives all the free space to the logical volume.
   - `-r` also resizes the filesystem on it.
   - Run `sudo lvs` to confirm the logical volume path.
5. Verify:
   ```bash
   df -h /
   ```
   The size should now match the new disk.

### Alternative: recreate the VM

`vagrant destroy -f` followed by `vagrant up --provider=vmware_desktop` creates a VM with the new size automatically. This erases everything inside the VM.

## What `setup.sh` does, step by step

1. Disables cloud-init and removes its netplan file, so cloud-init can't overwrite the network settings.
2. Finds the second network interface (the bridged adapter) by name.
3. Writes `/etc/netplan/01-static.yaml` with the static IP `192.168.10.200/24`, gateway `192.168.10.1`, and DNS servers `8.8.8.8` and `1.1.1.1`. Change these to match your network.
4. Applies the network config with `netplan apply`.
5. Installs `openssh-server` and enables it at boot.

## Troubleshooting (VMware on Windows)

### Error: "failed to load the utility service key file" (`vagrant-utility.client.crt` not found)

The Vagrant VMware Utility isn't installed. There is no `vagrant-vmware-utility` service, no `C:\ProgramData\HashiCorp\vagrant-vmware-desktop\certificates` folder, and no install directory. Vagrant needs the utility to control VMware, so both `vagrant up` and `vagrant provision` fail before they reach the scripts.

To fix it:

1. Download the Windows `.msi` installer from https://developer.hashicorp.com/vagrant/install/vmware and run it as administrator. It installs the service and generates the certificates.
2. Check that the service is running:
   ```powershell
   Get-Service *vagrant*
   ```
3. Check that the plugin is installed (`vagrant plugin install vagrant-vmware-desktop` if missing):
   ```powershell
   vagrant plugin list
   ```
4. Retry `vagrant up --provider=vmware_desktop`, or `vagrant provision` if the VM already exists.

### Error: installer says "requires a valid installation of VMware Workstation", or `127.0.0.1:9922` connection refused

VMware Workstation 26.x registers itself only in the 64-bit registry. The Vagrant VMware Utility (1.0.24) reads the 32-bit registry (`WOW6432Node`), so the installer can't find Workstation, and the service stops right after it starts. See [vagrant-vmware-desktop #177](https://github.com/hashicorp/vagrant-vmware-desktop/issues/177).

`bug-fixes.ps1` copies the needed registry values to the 32-bit view, restarts the service and tests port 9922. Run it from an admin PowerShell in this folder:

```powershell
powershell -ExecutionPolicy Bypass -File bug-fixes.ps1
```

- If the installer failed, run the script, then run the utility installer again.
- Success looks like `Running` and `TcpTestSucceeded : True`.
- Re-run the script if you change networks in VMware's Virtual Network Editor.
- If the service still stops, check `C:\ProgramData\HashiCorp\vagrant-vmware-desktop\logs\utility.log`.
