# Load VM_USER / VM_PASS from .env
File.foreach(File.join(__dir__, ".env")) do |line|
  key, value = line.strip.split("=", 2)
  ENV[key] = value if value
end

vm_user = ENV["VM_USER"]
vm_pass = ENV["VM_PASS"]

Vagrant.configure("2") do |config|
  config.vm.box = "bento/ubuntu-26.04"
  config.vm.hostname = vm_user
  config.vm.network "public_network"
  config.vm.provider "vmware_desktop" do |vb|
    vb.gui = true
    vb.vmx["displayName"] = vm_user
    vb.vmx["memsize"] = "11264"
    vb.vmx["numvcpus"] = "2"
    vb.vmx["ethernet0.virtualdev"] = "vmxnet3"  
    vb.vmx["ethernet1.virtualdev"] = "vmxnet3"  
    vb.linked_clone = false
  end
  # Size in bytes (Integer). The VMware plugin crashes on a "50GB" string.
  config.vm.disk :disk, size: 50 * 1024**3, primary: true

  config.vm.provision "setup", type: "shell", path: "setup.sh"
  config.vm.provision "create-user", type: "shell", path: "create-user.sh",
    env: { "NEW_USER" => vm_user, "NEW_PASS" => vm_pass }
  config.vm.provision "docker", type: "shell", path: "setup-docker.sh",
    env: { "DOCKER_USER" => vm_user }
  config.vm.provision "resize-disk", type: "shell", path: "increase-disk-size.sh", run: "never"
end