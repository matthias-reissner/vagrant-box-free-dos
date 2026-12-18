$ErrorActionPreference = 'Stop'

$downloadUrl = 'https://download.freedos.org/1.4/FD14-FullUSB.zip'
$expectedSha256 = 'cd440cd165f5a8a184870cb615f525af182660c15f9bcf1e9d198ca19cedcaff'
$buildDirectory = Join-Path $env:TEMP ('freedos-build-' + [guid]::NewGuid().ToString('N'))
$archivePath = Join-Path $buildDirectory 'FD14-FullUSB.zip'
$diskPath = Join-Path $buildDirectory 'FD14FULL.VMDK'
$installDiskPath = Join-Path $buildDirectory 'freedos-install-target.vdi'
$boxPath = Join-Path $buildDirectory 'freedos-virtualbox.box'
$outputDirectory = Join-Path $PSScriptRoot 'output'
$outputBoxPath = Join-Path $outputDirectory 'freedos-virtualbox.box'
$vmName = 'freedos-box-build-' + [guid]::NewGuid().ToString('N')
$vmRegistered = $false

$virtualBoxManage = Join-Path $env:ProgramFiles 'Oracle\VirtualBox\VBoxManage.exe'
if (-not (Test-Path -LiteralPath $virtualBoxManage)) {
    throw "VirtualBox VBoxManage.exe was not found at '$virtualBoxManage'."
}

$vagrantCommand = Get-Command vagrant.exe -ErrorAction SilentlyContinue
if (-not $vagrantCommand) {
    throw 'Vagrant is not installed or is not on PATH.'
}

$curlCommand = Get-Command curl.exe -ErrorAction SilentlyContinue
if (-not $curlCommand) {
    throw 'curl.exe is not available. Install a supported Windows version with curl.exe on PATH.'
}

function Invoke-ExternalCommand {
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [Parameter(Mandatory = $true)][string]$FailureMessage
    )

    & $FilePath @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw $FailureMessage
    }
}

function Send-GuestScancodes {
    param([Parameter(Mandatory = $true)][string[]]$Scancodes)

    Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments (
        @('controlvm', $vmName, 'keyboardputscancode') + $Scancodes
    ) -FailureMessage "Could not send keyboard input to the temporary FreeDOS VM."
}

function Wait-ForInstallerPrompt {
    param([Parameter(Mandatory = $true)][int]$TimeoutSeconds)

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    do {
        $screenText = (& $virtualBoxManage debugvm $vmName info vgatext 2>&1 | Out-String)
        if ($LASTEXITCODE -ne 0) {
            throw 'Could not read the FreeDOS installer screen.'
        }
        if ($screenText -match 'Soll jetzt neu gestartet werden\?') {
            return
        }
        Start-Sleep -Seconds 5
    } while ((Get-Date) -lt $deadline)

    throw "FreeDOS installation did not finish within $TimeoutSeconds seconds."
}

try {
    Push-Location $PSScriptRoot
    New-Item -ItemType Directory -Path $buildDirectory | Out-Null
    New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null

    Write-Host 'Downloading the official FreeDOS 1.4 FullUSB image...'
    Invoke-ExternalCommand -FilePath $curlCommand.Source -Arguments @(
        '--fail', '--location', '--retry', '3', '--connect-timeout', '30', '--progress-bar',
        '--output', $archivePath, $downloadUrl
    ) -FailureMessage 'Could not download the official FreeDOS archive.'

    $actualSha256 = (Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actualSha256 -ne $expectedSha256) {
        throw "FreeDOS archive SHA-256 mismatch. Expected $expectedSha256, got $actualSha256."
    }

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($archivePath, $buildDirectory)
    if (-not (Test-Path -LiteralPath $diskPath -PathType Leaf)) {
        throw 'Could not extract FD14FULL.VMDK from the official archive.'
    }

    Write-Host 'Creating a temporary VirtualBox VM from the FreeDOS disk...'
    Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments @(
        'createvm', '--name', $vmName, '--ostype', 'DOS', '--register', '--basefolder', $buildDirectory
    ) -FailureMessage 'Could not create the temporary VirtualBox VM.'
    $vmRegistered = $true

    Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments @(
        'modifyvm', $vmName, '--memory', '128', '--cpus', '1',
        '--nic1', 'nat', '--boot1', 'disk', '--boot2', 'none',
        '--boot3', 'none', '--boot4', 'none', '--firmware', 'bios',
        '--graphicscontroller', 'vboxvga', '--mouse', 'ps2'
    ) -FailureMessage 'Could not configure the temporary VirtualBox VM.'

    Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments @(
        'storagectl', $vmName, '--name', 'IDE', '--add', 'ide', '--controller', 'PIIX4'
    ) -FailureMessage 'Could not create the VM IDE controller.'

    Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments @(
        'createmedium', 'disk', '--filename', $installDiskPath, '--size', '4096', '--format', 'VDI'
    ) -FailureMessage 'Could not create the FreeDOS installation target disk.'

    Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments @(
        'storageattach', $vmName, '--storagectl', 'IDE', '--port', '0',
        '--device', '0', '--type', 'hdd', '--medium', $diskPath
    ) -FailureMessage 'Could not attach the FreeDOS installation medium.'

    Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments @(
        'storageattach', $vmName, '--storagectl', 'IDE', '--port', '1',
        '--device', '0', '--type', 'hdd', '--medium', $installDiskPath
    ) -FailureMessage 'Could not attach the FreeDOS installation target disk.'

    Write-Host 'Installing FreeDOS 1.4 with German language and keyboard settings...'
    Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments @(
        'startvm', $vmName, '--type', 'headless'
    ) -FailureMessage 'Could not start the temporary FreeDOS installer VM.'

    Start-Sleep -Seconds 15
    Send-GuestScancodes -Scancodes @('50', 'd0', '1c', '9c')
    Start-Sleep -Seconds 3
    Send-GuestScancodes -Scancodes @('1c', '9c')
    Start-Sleep -Seconds 3
    Send-GuestScancodes -Scancodes @('1c', '9c')
    Start-Sleep -Seconds 5
    Send-GuestScancodes -Scancodes @('48', 'c8', '1c', '9c')
    Start-Sleep -Seconds 5
    Send-GuestScancodes -Scancodes @('1c', '9c')

    Start-Sleep -Seconds 25
    Send-GuestScancodes -Scancodes @('50', 'd0', '1c', '9c')
    Start-Sleep -Seconds 3
    Send-GuestScancodes -Scancodes @('1c', '9c')
    Start-Sleep -Seconds 3
    Send-GuestScancodes -Scancodes @('1c', '9c')
    Start-Sleep -Seconds 5
    Send-GuestScancodes -Scancodes @('48', 'c8', '1c', '9c')
    Start-Sleep -Seconds 30
    Send-GuestScancodes -Scancodes @('1c', '9c')
    Start-Sleep -Seconds 3
    Send-GuestScancodes -Scancodes @('1c', '9c')
    Start-Sleep -Seconds 3
    Send-GuestScancodes -Scancodes @('1c', '9c')
    Start-Sleep -Seconds 3
    Send-GuestScancodes -Scancodes @('48', 'c8', '1c', '9c')

    Write-Host 'Waiting for FreeDOS package installation to finish...'
    Wait-ForInstallerPrompt -TimeoutSeconds 900
    Send-GuestScancodes -Scancodes @('50', 'd0', '1c', '9c')
    Start-Sleep -Seconds 10

    $dosCommands = @(
        'KEYB US',
        'ECHO KEYB GR >> FDAUTO.BAT',
        'ECHO CTMOUSE /P >> FDAUTO.BAT',
        'CTMOUSE /P',
        'KEYB GR',
        'FDAPM POWEROFF'
    )
    foreach ($command in $dosCommands) {
        Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments @(
            'controlvm', $vmName, 'keyboardputstring', $command
        ) -FailureMessage "Could not type '$command' in the FreeDOS VM."
        Send-GuestScancodes -Scancodes @('1c', '9c')
        Start-Sleep -Seconds 3
    }

    Start-Sleep -Seconds 15
    $vmInfo = & $virtualBoxManage showvminfo $vmName --machinereadable
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not inspect the temporary FreeDOS VM after installation.'
    }
    if (-not ($vmInfo -match 'VMState="poweroff"')) {
        Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments @(
            'controlvm', $vmName, 'poweroff'
        ) -FailureMessage 'Could not power off the temporary FreeDOS VM.'
    }

    Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments @(
        'storageattach', $vmName, '--storagectl', 'IDE', '--port', '0',
        '--device', '0', '--medium', 'none'
    ) -FailureMessage 'Could not detach the FreeDOS installation medium.'
    Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments @(
        'storageattach', $vmName, '--storagectl', 'IDE', '--port', '1',
        '--device', '0', '--medium', 'none'
    ) -FailureMessage 'Could not detach the installed FreeDOS disk.'
    Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments @(
        'storageattach', $vmName, '--storagectl', 'IDE', '--port', '0',
        '--device', '0', '--type', 'hdd', '--medium', $installDiskPath
    ) -FailureMessage 'Could not set the installed FreeDOS disk as the boot disk.'

    Write-Host 'Verifying the installed FreeDOS system boots from its own disk...'
    Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments @(
        'startvm', $vmName, '--type', 'headless'
    ) -FailureMessage 'Could not boot the installed FreeDOS system.'
    Start-Sleep -Seconds 45
    $bootScreenshot = Join-Path $buildDirectory 'freedos-first-boot.png'
    Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments @(
        'controlvm', $vmName, 'screenshotpng', $bootScreenshot
    ) -FailureMessage 'Could not capture the installed FreeDOS boot screen.'
    Invoke-ExternalCommand -FilePath $virtualBoxManage -Arguments @(
        'controlvm', $vmName, 'poweroff'
    ) -FailureMessage 'Could not stop the verified FreeDOS VM.'

    Write-Host 'Packaging the VM as a Vagrant box...'
    Invoke-ExternalCommand -FilePath $vagrantCommand.Source -Arguments @(
        'package', '--base', $vmName, '--output', $boxPath
    ) -FailureMessage 'Vagrant could not package the FreeDOS VM.'

    Copy-Item -LiteralPath $boxPath -Destination $outputBoxPath -Force
    Write-Host "Created $outputBoxPath"
}
finally {
    if ($vmRegistered) {
        $vmInfo = & $virtualBoxManage showvminfo $vmName --machinereadable 2>$null
        if ($LASTEXITCODE -eq 0 -and -not ($vmInfo -match 'VMState="poweroff"')) {
            & $virtualBoxManage controlvm $vmName poweroff
            if ($LASTEXITCODE -ne 0) {
                Write-Warning "Could not power off temporary VirtualBox VM '$vmName'."
            }
        }
        & $virtualBoxManage unregistervm $vmName --delete
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Could not completely remove temporary VirtualBox VM '$vmName'."
        }
    }
    if (Test-Path -LiteralPath $buildDirectory) {
        Remove-Item -LiteralPath $buildDirectory -Recurse -Force
    }
    Pop-Location
}
