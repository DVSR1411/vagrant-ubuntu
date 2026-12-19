# Ubuntu VM with Vagrant + VMware

Run all commands in PowerShell from this folder.

## Files in this folder

| File | What it does |
|---|---|
| `Vagrantfile` | Describes the VM: box (base image), name, CPU, memory, disk, network, and which scripts run after boot. Reads your user name and password from `.env`. |
| `.env` | Your login user for the VM (`VM_USER`) and its password (`VM_PASS`). Git ignores it, so it is never committed. |
| `setup.sh` | First provisioning script. Sets a static IP (`192.168.1.200`) on the bridged network card and installs and enables SSH. |
| `create-user.sh` | Second provisioning script. Creates the user from `.env` with sudo rights and turns on SSH password login. |
| `setup-docker.sh` | Third provisioning script. Installs Docker and gives only the `.env` user access to it. |
| `increase-disk-size.sh` | Run only on request, after you enlarge the disk. Grows the partition and filesystem inside the VM to use the new space. |
| `bug-fixes.ps1` | Windows-only fix for the Vagrant VMware Utility with VMware Workstation 26.x. See Troubleshooting. |

## Prerequisites (once)

1. Install VMware Workstation (Windows) or Fusion (Mac).
2. Install Vagrant.
3. Install the Vagrant VMware Utility. It lets Vagrant control VMware.
4. Install the Vagrant plugin:
   ```powershell
   vagrant plugin install vagrant-vmware-desktop
   ```
5. Create `.env` in this folder with your user name and password:
   ```
   VM_USER=youruser
   VM_PASS=yourpassword
   ```
   Every `vagrant` command reads this file, so they all fail if it is missing. Use one `KEY=value` per line, with no spaces or quotes around `=`.

## 1. Create a new VM

```powershell
vagrant up --provider=vmware_desktop
```

What happens:
1. Vagrant reads `VM_USER` and `VM_PASS` from `.env`.
2. It downloads the box `bento/ubuntu-26.04` (first time only).
3. It creates the VM with the name, disk size, CPU and memory from the `Vagrantfile`. It adds two network cards: NAT (Vagrant uses it for `vagrant ssh`) and bridged (puts the VM on your home network). Vagrant asks which Windows adapter to bridge to.
4. It boots the VM and runs the provisioning scripts in this order:
   1. `setup.sh`: static IP `192.168.1.200` and SSH.
   2. `create-user.sh`: creates your user with sudo rights.
   3. `setup-docker.sh`: installs Docker and adds your user to the `docker` group.

Log in as your user (password from `.env`):
```powershell
ssh youruser@192.168.1.200
```
Or use `vagrant ssh`, which logs in as the built-in `vagrant` user with an SSH key. That user's password is `vagrant`. Change it with `passwd`, because the bridged network makes the VM reachable from your LAN.

Check that your user has sudo and Docker access:
```powershell
vagrant ssh -c "id youruser"
```
The output should list the `sudo` and `docker` groups.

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
| Re-run all provisioning scripts | `vagrant provision` | Runs `setup.sh`, `create-user.sh` and `setup-docker.sh` again on the running VM. |
| Re-run one script | `vagrant provision --provision-with create-user` | Runs only that script. The names are `setup`, `create-user`, `docker` and `resize-disk`. |
| Change your user's password | Edit `VM_PASS` in `.env`, then `vagrant provision --provision-with create-user` | Sets the new password. |
| Apply changed CPU, memory or network settings | `vagrant reload` | Restarts the VM and re-reads the `Vagrantfile`. |
| Both of the above | `vagrant reload --provision` | Restarts, then re-runs the scripts. |
| Start a stopped VM and run the scripts | `vagrant up --provision` | Boots the VM and provisions it. |
| Stop the VM | `vagrant halt` | Shuts the VM down and keeps its data. |
| Check the state | `vagrant status` | Shows whether the VM is running. |

If `vagrant up` hangs or fails while `setup.sh` runs, that is usually the network change dropping Vagrant's SSH connection. Run `vagrant reload` to recover.

`setup-docker.sh` stops early if Docker is already installed, and the early stop skips the `docker` group step. If you change `VM_USER` after the first run, add the new user by hand: `vagrant ssh -c "sudo usermod -aG docker newuser"`.

Changing `VM_USER` does not rename or remove the old user. `create-user.sh` creates the new user and leaves the old one in place.

## 4. Increase the disk size

Growing a disk is two jobs: enlarge the virtual disk on the host, then grow the partition and filesystem inside the VM. Vagrant only does the first job. The second is always done by `increase-disk-size.sh`.

### Option 1: Change the size in the `Vagrantfile` (simplest)

1. Edit the size in the `Vagrantfile`, for example from 50 GB to 100 GB:
   ```ruby
   config.vm.disk :disk, size: 100 * 1024**3, primary: true
   ```
   Write the size as a number of bytes, as shown. The VMware plugin (3.0.5) crashes with `comparison of String with Integer failed` if you write a string like `"100GB"`.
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
- The `bento/ubuntu-26.04` box ships with a 64 GB disk. The `Vagrantfile` asks for 50 GB, which is smaller, so Vagrant keeps 64 GB. Only sizes above 64 GB change anything. The disk is not preallocated, so it only uses host space for data actually written.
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
     & "C:\Program Files\VMware\VMware Workstation\vmware-vdiskmanager.exe" -x 100GB "C:\path\to\disk.vmdk"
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
- `--provision-with resize-disk` runs only this script and skips the other provisioning scripts.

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
2. Finds the second network interface (the bridged adapter, usually `eth1`) by name. The first one (`eth0`) is the NAT adapter that Vagrant uses.
3. Writes `/etc/netplan/99-static.yaml` with the static IP `192.168.1.200/24`, gateway `192.168.1.1`, and DNS servers `8.8.8.8` and `1.1.1.1`. Change these to match your network, and pick an IP outside your router's DHCP range.
   - The file is named `99-*` on purpose. Vagrant writes `/etc/netplan/50-vagrant.yaml` on every boot, and that file turns DHCP on for the bridged adapter. Netplan reads files in name order and later files win, so `99-static.yaml` overrides it.
   - It also deletes the old `01-static.yaml` from earlier versions of this script.
4. Applies the network config with `netplan apply`.
5. Installs `openssh-server` and enables it at boot.

## What `create-user.sh` does

1. Creates `VM_USER` with a home folder, the bash shell and membership of the `sudo` group. It skips this step if the user already exists, which also means an existing user is not added to `sudo`.
2. Sets the user's password to `VM_PASS`. This runs every time, so editing `.env` and re-provisioning changes the password.
3. Turns on SSH password login (`/etc/ssh/sshd_config.d/60-password-auth.conf`) and restarts SSH.

## What `setup-docker.sh` does

1. Stops early if Docker is already installed.
2. Adds Docker's official apt repository and installs Docker Engine, the CLI, containerd, and the Buildx and Compose plugins.
3. Starts Docker and enables it at boot.
4. Adds `VM_USER`, and only that user, to the `docker` group, so it can run `docker` without `sudo`. This takes effect at the user's next login.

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
