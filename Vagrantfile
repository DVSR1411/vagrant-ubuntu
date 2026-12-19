Vagrant.configure("2") do |config|
  config.vm.box = "bento/ubuntu-26.04"
  config.vm.network "public_network", bridge: "en1"
  config.vm.provider "virtualbox" do |vb|
    vb.gui = true
    vb.vmx["memsize"] = "32768"
    vb.vmx["numvcpus"] = "4"
    vb.vmx["ethernet0.virtualdev"] = "vmxnet3"  
    vb.vmx["ethernet1.virtualdev"] = "vmxnet3"  
    vb.linked_clone = false
  end
  config.vm.disk :disk, size: "50GB", primary: true
  config.vm.provision "shell", path: "setup.sh"
  config.vm.provision "shell", path: "setup-docker.sh"
  config.vm.provision "resize-disk", type: "shell", path: "increase-disk-size.sh", run: "never"
end