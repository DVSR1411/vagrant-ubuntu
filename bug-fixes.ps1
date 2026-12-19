$k = 'HKLM:\SOFTWARE\WOW6432Node\VMware, Inc.\VMware Workstation'
New-Item -Path $k -Force | Out-Null
New-ItemProperty $k -Name InstallPath    -Value 'C:\Program Files\VMware\VMware Workstation\' -Force | Out-Null
New-ItemProperty $k -Name InstallPath64  -Value 'C:\Program Files\VMware\VMware Workstation\x64\' -Force | Out-Null
New-ItemProperty $k -Name ProductVersion -Value '26.5.0.25993741' -Force | Out-Null

# Utility service reads 'Core' from the 32-bit view to find the product key
New-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\VMware, Inc.' -Name Core -Value 'VMware Workstation' -Force | Out-Null

# Utility reads vmnet config (NAT/DHCP/port forwards) from the 32-bit view too.
# This is a snapshot: re-run if you change networks in Virtual Network Editor.
reg.exe copy 'HKLM\SOFTWARE\VMware, Inc.\VMnetLib' 'HKLM\SOFTWARE\WOW6432Node\VMware, Inc.\VMnetLib' /s /f /reg:64

Restart-Service VagrantVMware
Start-Sleep -Seconds 3
Get-Service VagrantVMware
Test-NetConnection 127.0.0.1 -Port 9922 | Select-Object TcpTestSucceeded
