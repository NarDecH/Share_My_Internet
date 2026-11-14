#Requires -Version 5.1
<#
.SYNOPSIS
    Share My Internet - โปรแกรมแชร์อินเตอร์เน็ตระหว่างการ์ดเครือข่าย (Windows ICS)
.DESCRIPTION
    ตรวจว่าการ์ด LAN/Wi-Fi ตัวไหนมีอินเตอร์เน็ต, ให้เลือกต้นทาง (Public) และปลายทาง (Private)
    และตั้งค่าให้กลับมาแชร์อัตโนมัติหลังรีสตาร์ท Windows ได้
.NOTES
    โหมดการใช้งาน:
    (ไม่มีพารามิเตอร์)  เปิดหน้าจอ GUI (self-elevate เป็น admin)
    -ApplySaved          โหมดเงียบสำหรับ Scheduled Task: อ่าน config.json แล้ว re-apply
    -ConsoleCheck        แสดงสถานะการ์ด/อินเตอร์เน็ต/ICS ในหน้าจอ console (สำหรับตรวจสอบ)
    -TestConfig          ทดสอบบันทึก/อ่าน config.json (ใช้ไฟล์ชั่วคราว)
#>
param(
    [switch]$ApplySaved,
    [switch]$ConsoleCheck,
    [switch]$TestConfig,
    [switch]$LoadFunctionsOnly
)

# ------------------------------------------------------------------ paths / constants
$script:ScriptPath    = $PSCommandPath
$script:ScriptDir     = $PSScriptRoot
if (-not $script:ScriptDir) { $script:ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path }
$script:ConfigPath    = Join-Path $script:ScriptDir 'config.json'
$script:ApplyLogPath  = Join-Path $script:ScriptDir 'apply.log'
$script:TaskName      = 'ShareMyInternet-AutoApply'

$script:IsHeadless = $false
$script:LogBox     = $null

# ------------------------------------------------------------------ logging
function Add-FileLogLine {
    param([string]$Line)
    try {
        if ((Test-Path $script:ApplyLogPath) -and ((Get-Item $script:ApplyLogPath).Length -gt 1MB)) {
            Set-Content -Path $script:ApplyLogPath -Value ("--- log trimmed {0} ---" -f (Get-Date)) -Encoding UTF8
        }
        Add-Content -Path $script:ApplyLogPath -Value $Line -Encoding UTF8
    } catch { }
}

function Write-Log {
    param(
        [string]$Message,
        [ValidateSet('INFO', 'OK', 'WARN', 'ERROR')][string]$Level = 'INFO'
    )
    $line = "[{0}] [{1}] {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    if ($script:IsHeadless) {
        Add-FileLogLine -Line $line
        Write-Host $line
    }
    elseif ($script:LogBox) {
        $null = $script:LogBox.AppendText($line + [Environment]::NewLine)
        $script:LogBox.SelectionStart = $script:LogBox.TextLength
        $script:LogBox.ScrollToCaret()
        $script:LogBox.Refresh()
    }
    else {
        Write-Host $line
    }
}

# ------------------------------------------------------------------ config
function Save-Config {
    param([string]$PublicAdapter, [string[]]$PrivateAdapters, [bool]$AutoStart)
    $esc = { param($s) $s -replace '\\', '\\' -replace '"', '\"' }
    $privParts = @($PrivateAdapters | Where-Object { $_ }) | ForEach-Object { '"' + (& $esc $_) + '"' }
    $privJson  = $privParts -join ', '
    $auto      = if ($AutoStart) { 'true' } else { 'false' }
    $stamp     = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $json = @"
{
  "public": "$(& $esc $PublicAdapter)",
  "private": [$privJson],
  "autoStart": $auto,
  "updatedAt": "$stamp"
}
"@
    Set-Content -Path $script:ConfigPath -Value $json -Encoding UTF8
}

function Read-Config {
    if (-not (Test-Path $script:ConfigPath)) { return $null }
    try {
        $cfg = Get-Content $script:ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($cfg) { $cfg.private = @($cfg.private | Where-Object { $_ }) }
        return $cfg
    } catch {
        Write-Log ("อ่าน config.json ไม่สำเร็จ: " + $_.Exception.Message) 'WARN'
        return $null
    }
}

# ------------------------------------------------------------------ network detection
# ตรวจว่าการ์ดไหนมีอินเตอร์เน็ต จาก Network Connection Profile (ข้อมูลเดียวกับ Network List Manager)
# IPv4Connectivity/IPv6Connectivity: Disconnected / NoTraffic / Subnet / LocalNetwork / Internet
function Get-InternetMap {
    $map = @{}
    try {
        foreach ($p in Get-NetConnectionProfile) {
            $net = ($p.IPv4Connectivity -eq 'Internet') -or ($p.IPv6Connectivity -eq 'Internet')
            $map[[int]$p.InterfaceIndex] = $net
        }
    } catch {
        Write-Log ("ตรวจสถานะอินเตอร์เน็ตไม่สำเร็จ: " + $_.Exception.Message) 'WARN'
    }
    return $map
}

function Get-AdapterInventory {
    $netMap = Get-InternetMap
    $rows = @()
    foreach ($a in (Get-NetAdapter | Where-Object { $_.Status -ne 'Not Present' } | Sort-Object Name)) {
        $hasNet = $false
        if ($netMap.ContainsKey([int]$a.ifIndex)) { $hasNet = [bool]$netMap[[int]$a.ifIndex] }
        $ip = ''
        try {
            $ipObj = Get-NetIPAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                     Where-Object { $_.IPAddress -notlike '169.254.*' } | Select-Object -First 1
            if ($ipObj) { $ip = $ipObj.IPAddress }
        } catch { }
        $rows += [pscustomobject]@{
            Name          = $a.Name
            Description   = $a.InterfaceDescription
            Status        = $a.Status
            IP            = $ip
            HasInternet   = $hasNet
            InterfaceGuid = $a.InterfaceGuid
        }
    }
    return $rows
}

function Convert-StatusText {
    param([string]$Status)
    switch ($Status) {
        'Up'           { return 'เชื่อมต่อแล้ว' }
        'Disconnected' { return 'ไม่ได้เชื่อมต่อ' }
        'Disabled'     { return 'ปิดใช้งาน' }
        'Not Present'  { return 'ไม่มีอุปกรณ์' }
        default        { return $Status }
    }
}

# ------------------------------------------------------------------ ICS (Internet Connection Sharing)
function Get-IcsStateMap {
    $map = @{}
    try {
        $mgr = New-Object -ComObject HNetCfg.HNetShare
        foreach ($conn in $mgr.EnumEveryConnection) {
            $props = $mgr.NetConnectionProps.Invoke($conn)
            $cfg   = $mgr.INetSharingConfigurationForINetConnection.Invoke($conn)
            $map[$props.Name] = [pscustomobject]@{
                Enabled = [bool]$cfg.SharingEnabled
                Type    = [int]$cfg.SharingConnectionType   # 0 = Public, 1 = Private
                Device  = $props.DeviceName
            }
        }
        if ($map.Count -eq 0) {
            Write-Log 'ICS: ไม่พบ connection ใดเลย — ถ้ารันอยู่แบบไม่ใช่ admin ให้ลองรันแบบ admin (ตัวโปรแกรมหลักจะขอสิทธิ์ admin เองอัตโนมัติ)' 'WARN'
        }
    } catch {
        Write-Log ("อ่านสถานะ ICS ไม่สำเร็จ: " + $_.Exception.Message) 'WARN'
    }
    return $map
}

function Ensure-IcsService {
    $svc = Get-Service -Name 'SharedAccess' -ErrorAction Stop
    if ($svc.StartType -ne [System.ServiceProcess.ServiceStartMode]::Automatic) {
        Set-Service -Name 'SharedAccess' -StartupType Automatic -ErrorAction Stop
        Write-Log "ตั้งค่าบริการ 'SharedAccess' (ICS) ให้เริ่มอัตโนมัติแล้ว"
    }
    if ($svc.Status -ne [System.ServiceProcess.ServiceControllerStatus]::Running) {
        Start-Service -Name 'SharedAccess' -ErrorAction Stop
        Write-Log "เริ่มบริการ 'SharedAccess' (ICS) แล้ว"
    }
}

function Restart-IcsService {
    # หลังการ DisableSharing บริการ ICS มักเข้าสถานะค้าง (Enable กลับจะ fail 0x80040201)
    # การรีสตาร์ทบริการจะรีเซ็ตสถานะให้เปิดแชร์ต่อได้
    try {
        Stop-Service -Name 'SharedAccess' -Force -ErrorAction SilentlyContinue
        $i = 0
        while (((Get-Service -Name 'SharedAccess').Status -ne 'Stopped') -and ($i -lt 10)) { Start-Sleep -Seconds 1; $i++ }
        Start-Service -Name 'SharedAccess'
        $i = 0
        while (((Get-Service -Name 'SharedAccess').Status -ne 'Running') -and ($i -lt 15)) { Start-Sleep -Seconds 1; $i++ }
        Write-Log 'รีสตาร์ทบริการ ICS (SharedAccess) เพื่อรีเซ็ตสถานะการแชร์'
    } catch {
        Write-Log ("รีสตาร์ทบริการ ICS ไม่สำเร็จ: " + $_.Exception.Message) 'WARN'
    }
}

function Get-IcsPairs {
    $mgr = New-Object -ComObject HNetCfg.HNetShare
    $pairs = New-Object System.Collections.ArrayList
    foreach ($conn in $mgr.EnumEveryConnection) {
        $props = $mgr.NetConnectionProps.Invoke($conn)
        $cfg   = $mgr.INetSharingConfigurationForINetConnection.Invoke($conn)
        [void]$pairs.Add(@{ Name = $props.Name; Cfg = $cfg })
    }
    return $pairs
}

function Invoke-ApplySharing {
    param(
        [AllowEmptyString()][string]$PublicAdapter,
        [string[]]$PrivateAdapters = @()
    )
    Ensure-IcsService

    $desired = @{}
    if ($PublicAdapter) { $desired[$PublicAdapter] = 0 }
    foreach ($p in $PrivateAdapters) { if ($p -and $p -ne $PublicAdapter) { $desired[$p] = 1 } }
    if ($desired.Count -eq 0) { throw 'ยังไม่ได้ระบุการ์ดต้นทาง/ปลายทาง' }

    # การ์ดที่ถูกสั่งแต่ไม่พบในระบบ
    $pairs = Get-IcsPairs
    $existingNames = @($pairs | ForEach-Object { $_.Name })
    $missing = @($desired.Keys | Where-Object { $existingNames -notcontains $_ })
    if ($desired.ContainsKey($PublicAdapter) -and ($PublicAdapter -in $missing)) {
        throw "ไม่พบการ์ดต้นทาง '$PublicAdapter' ในระบบ"
    }
    foreach ($m in $missing) { Write-Log "ไม่พบการ์ด '$m' (อาจถูกปิดใช้งานหรือถอดออก) — ข้ามไปก่อน" 'WARN' }

    # ขั้นที่ 1: ปิดการแชร์เดิมที่ไม่ตรงกับค่าที่ต้องการ (กัน state ค้าง เช่น public ตัวเก่า)
    $disabled = 0
    foreach ($item in $pairs) {
        if (-not $item.Cfg.SharingEnabled) { continue }
        $name = $item.Name
        $want = $null
        if ($desired.ContainsKey($name)) { $want = [int]$desired[$name] }
        if ($null -eq $want -or $want -ne [int]$item.Cfg.SharingConnectionType) {
            try {
                $item.Cfg.DisableSharing()
                $disabled++
                Write-Log "ยกเลิกการแชร์เดิมของ '$name'"
            } catch {
                Write-Log ("ยกเลิกการแชร์เดิมของ '$name' ไม่สำเร็จ: " + $_.Exception.Message) 'ERROR'
                throw
            }
        }
    }
    # ถ้ามีการปิดการแชร์ บริการ ICS จะเข้าสถานะค้าง — ต้องรีสตาร์ทก่อนเปิดใหม่ ไม่งั้น EnableSharing จะ fail (0x80040201)
    if ($disabled -gt 0) {
        Restart-IcsService
        Start-Sleep -Seconds 2
    }

    # ขั้นที่ 2: เปิดการแชร์ตามค่าที่ตั้งไว้ (retry + รีสตาร์ทบริการเมื่อเจอปัญหา)
    $lastError = $null
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        $pairs = Get-IcsPairs   # ดึง COM ชุดใหม่ทุกครั้ง กัน reference ค้าง
        $pending = @($pairs | Where-Object {
            $desired.ContainsKey($_.Name) -and (
                (-not $_.Cfg.SharingEnabled) -or
                ([int]$_.Cfg.SharingConnectionType -ne [int]$desired[$_.Name])
            )
        })
        if ($pending.Count -eq 0) { break }

        $failed = $false
        foreach ($item in $pending) {
            $want = [int]$desired[$item.Name]
            $roleText = if ($want -eq 0) { 'ต้นทาง (Public)' } else { 'ปลายทาง (Private)' }
            try {
                $item.Cfg.EnableSharing($want)
                Write-Log "เปิดแชร์ '$($item.Name)' เป็น$roleText แล้ว"
            } catch {
                $lastError = $_.Exception.Message
                Write-Log ("เปิดแชร์ '$($item.Name)' ไม่สำเร็จ (พยายามครั้งที่ $attempt): " + $lastError) 'ERROR'
                $failed = $true
                break
            }
        }
        if (-not $failed) { break }
        if ($attempt -lt 3) {
            Restart-IcsService
            Start-Sleep -Seconds 2
        } else {
            throw ("เปิดแชร์ไม่สำเร็จหลังพยายาม 3 ครั้ง: " + $lastError)
        }
    }

    # ตรวจความสมบูรณ์
    $pairs = Get-IcsPairs
    $enabledCount = 0
    foreach ($item in $pairs) {
        if ($desired.ContainsKey($item.Name) -and $item.Cfg.SharingEnabled -and
            ([int]$item.Cfg.SharingConnectionType -eq [int]$desired[$item.Name])) {
            $enabledCount++
        }
    }
    return $enabledCount
}

function Invoke-DisableAllSharing {
    $mgr = New-Object -ComObject HNetCfg.HNetShare
    $count = 0
    foreach ($conn in $mgr.EnumEveryConnection) {
        $props = $mgr.NetConnectionProps.Invoke($conn)
        $cfg   = $mgr.INetSharingConfigurationForINetConnection.Invoke($conn)
        if ($cfg.SharingEnabled) {
            try {
                $cfg.DisableSharing()
                $count++
                Write-Log "ยกเลิกการแชร์ของ '$($props.Name)' แล้ว"
            } catch {
                Write-Log ("ยกเลิกการแชร์ของ '$($props.Name)' ไม่สำเร็จ: " + $_.Exception.Message) 'ERROR'
            }
        }
    }
    if ($count -eq 0) { Write-Log 'ไม่มีการ์ดที่กำลังแชร์อยู่' }
    return $count
}

# ------------------------------------------------------------------ scheduled task (auto-start after reboot)
function Test-AutoTask {
    return ($null -ne (Get-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue))
}

function Register-AutoTask {
    $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $user  = "$env:USERDOMAIN\$env:USERNAME"
    $action    = New-ScheduledTaskAction -Execute $psExe `
                 -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -ApplySaved' -f $script:ScriptPath)
    $trigger   = New-ScheduledTaskTrigger -AtLogOn -User $user
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
    $settings  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
                 -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 15) -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName $script:TaskName -Action $action -Trigger $trigger `
                           -Principal $principal -Settings $settings -Force -ErrorAction Stop | Out-Null
}

function Unregister-AutoTask {
    Unregister-ScheduledTask -TaskName $script:TaskName -Confirm:$false -ErrorAction Stop
}

# ------------------------------------------------------------------ headless mode (-ApplySaved)
function Start-HeadlessApply {
    Write-Log 'เริ่มโหมดใช้ค่าที่บันทึกไว้ (ApplySaved)'
    $cfg = Read-Config
    if (-not $cfg -or -not $cfg.autoStart) {
        Write-Log 'ไม่มี config หรือปิดโหมดอัตโนมัติ (autoStart=false) ไว้ — ไม่ทำอะไร'
        return 0
    }
    if (-not $cfg.public) {
        Write-Log 'config ไม่ระบุการ์ดต้นทาง (public) — ไม่ทำอะไร' 'WARN'
        return 1
    }
    $priv = @($cfg.private | Where-Object { $_ })

    # รอให้เครือข่ายพร้อมหลังบูตเครื่อง (สูงสุด ~150 วินาที)
    $deadline = (Get-Date).AddSeconds(150)
    $attempt  = 0
    while ((Get-Date) -lt $deadline) {
        $attempt++
        try {
            $adapters = Get-AdapterInventory
            $pubFound = $adapters | Where-Object { $_.Name -eq $cfg.public -and $_.Status -ne 'Disabled' }
            if (-not $pubFound) { throw "ยังไม่พบการ์ดต้นทาง '$($cfg.public)'" }

            $missing = @($priv | Where-Object {
                $n = $_
                -not ($adapters | Where-Object { $_.Name -eq $n -and $_.Status -ne 'Disabled' })
            })
            if ($missing.Count -gt 0) {
                Write-Log ("รอการ์ดปลายทาง: " + ($missing -join ', ')) 'INFO'
            }

            $null = Invoke-ApplySharing -PublicAdapter $cfg.public -PrivateAdapters $priv
            Write-Log ("ใช้ค่าตั้งเดิมเรียบร้อย: ต้นทาง '" + $cfg.public + "' -> ปลายทาง: " + ($priv -join ', '))
            return 0
        } catch {
            Write-Log ("ยังทำไม่สำเร็จ (ครั้งที่ $attempt): " + $_.Exception.Message) 'WARN'
            Start-Sleep -Seconds 6
        }
    }
    Write-Log 'หมดเวลารอ (150 วินาที) — ยกเลิกการใช้ค่าเดิมครั้งนี้' 'ERROR'
    return 1
}

# ------------------------------------------------------------------ console check mode (-ConsoleCheck)
function Show-ConsoleCheck {
    Write-Host '=== Share My Internet — Console Check ==='
    Write-Host ''

    $rows = Get-AdapterInventory
    $ics  = Get-IcsStateMap
    $lines = foreach ($r in $rows) {
        $role = '-'
        if ($ics.ContainsKey($r.Name) -and $ics[$r.Name].Enabled) {
            $role = if ($ics[$r.Name].Type -eq 0) { 'Public (ต้นทาง)' } else { 'Private (ปลายทาง)' }
        }
        [pscustomobject]@{
            'การ์ด'      = $r.Name
            'อุปกรณ์'    = $r.Description
            'สถานะ'     = (Convert-StatusText $r.Status)
            'IP'        = $(if ($r.IP) { $r.IP } else { '-' })
            'อินเตอร์เน็ต' = $(if ($r.HasInternet) { 'มี' } else { 'ไม่มี' })
            'ICS'       = $role
        }
    }
    $lines | Format-Table -AutoSize | Out-String -Width 200 | Write-Host

    $svc = Get-Service -Name 'SharedAccess' -ErrorAction SilentlyContinue
    if ($svc) {
        Write-Host ("บริการ SharedAccess (ICS): Status={0}, StartType={1}" -f $svc.Status, $svc.StartType)
    }
    $cfg = Read-Config
    if ($cfg) {
        Write-Host ("config.json: public='{0}', private=[{1}], autoStart={2}" -f $cfg.public, ($cfg.private -join ', '), $cfg.autoStart)
    } else {
        Write-Host 'config.json: ยังไม่มีไฟล์'
    }
    if (Test-AutoTask) { Write-Host ("Scheduled Task '{0}': ติดตั้งอยู่" -f $script:TaskName) }
    else { Write-Host ("Scheduled Task '{0}': ยังไม่ได้ติดตั้ง" -f $script:TaskName) }
}

# ------------------------------------------------------------------ config self-test mode (-TestConfig)
function Start-ConfigTest {
    $script:ConfigPath = Join-Path $env:TEMP 'smi-test-config.json'
    try {
        Save-Config -PublicAdapter 'Wi-Fi "test" \x' -PrivateAdapters @('Ethernet 2', 'LAN-ทดสอบ') -AutoStart $true
        $cfg = Read-Config
        Write-Host ("saved:   public='{0}', private=[{1}], autoStart={2}" -f $cfg.public, ($cfg.private -join ', '), $cfg.autoStart)
        $ok = ($cfg.public -eq 'Wi-Fi "test" \x') -and ($cfg.private.Count -eq 2) -and ($cfg.autoStart -eq $true)
        Write-Host ($(if ($ok) { 'RESULT: PASS' } else { 'RESULT: FAIL' }))
        return $ok
    } finally {
        if (Test-Path $script:ConfigPath) { Remove-Item $script:ConfigPath -Force -ErrorAction SilentlyContinue }
    }
}

# ================================================================== GUI MODE
function Show-Gui {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    try {
        Add-Type -TypeDefinition 'public static class DpiHelper { [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }' -ErrorAction SilentlyContinue
        [void][DpiHelper]::SetProcessDPIAware()
    } catch { }
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $script:Form = New-Object System.Windows.Forms.Form
    $script:Form.Text            = 'Share My Internet — แชร์อินเตอร์เน็ต LAN/Wi-Fi'
    $script:Form.Size            = New-Object System.Drawing.Size(880, 660)
    $script:Form.MinimumSize     = $script:Form.Size
    $script:Form.StartPosition   = 'CenterScreen'
    $script:Form.FormBorderStyle = 'FixedDialog'
    $script:Form.MaximizeBox     = $false
    $script:Form.Font            = New-Object System.Drawing.Font('Segoe UI', 9)

    # --- state
    $script:SelPublic  = $null
    $script:SelPrivate = New-Object 'System.Collections.Generic.List[string]'
    $script:AdapterRows = @{}

    # --- hint
    $lblHint = New-Object System.Windows.Forms.Label
    $lblHint.Location = New-Object System.Drawing.Point(12, 10)
    $lblHint.Size     = New-Object System.Drawing.Size(840, 36)
    $lblHint.Text     = "① กด 'รีเฟรช/ตรวจอินเตอร์เน็ต'  →  ② เลือกการ์ดในตาราง  →  ③ ตั้งเป็นต้นทาง/ปลายทาง  →  ④ กดเริ่มแชร์`nต้นทาง (Public) = การ์ดที่มีอินเตอร์เน็ต 1 การ์ด  |  ปลายทาง (Private) = การ์ดที่จะปล่อยเน็ตให้ (เลือกได้หลายการ์ด)"
    $script:Form.Controls.Add($lblHint)

    # --- adapter list
    $script:ListView = New-Object System.Windows.Forms.ListView
    $script:ListView.View         = 'Details'
    $script:ListView.FullRowSelect = $true
    $script:ListView.MultiSelect  = $false
    $script:ListView.HideSelection = $false
    $script:ListView.Location     = New-Object System.Drawing.Point(12, 52)
    $script:ListView.Size         = New-Object System.Drawing.Size(840, 292)
    $script:ListView.Anchor       = 'Top,Bottom,Left,Right'
    [void]$script:ListView.Columns.Add('การ์ดเครือข่าย', 130)
    [void]$script:ListView.Columns.Add('อุปกรณ์', 230)
    [void]$script:ListView.Columns.Add('สถานะ', 105)
    [void]$script:ListView.Columns.Add('IP Address', 110)
    [void]$script:ListView.Columns.Add('อินเตอร์เน็ต', 90)
    [void]$script:ListView.Columns.Add('บทบาทแชร์', 140)
    $script:Form.Controls.Add($script:ListView)

    # --- buttons
    function New-Button {
        param([string]$Text, [int]$Width)
        $b = New-Object System.Windows.Forms.Button
        $b.Text   = $Text
        $b.Width  = $Width
        $b.Height = 34
        return $b
    }

    $flow1 = New-Object System.Windows.Forms.FlowLayoutPanel
    $flow1.Location = New-Object System.Drawing.Point(12, 352)
    $flow1.Size     = New-Object System.Drawing.Size(840, 42)
    $flow1.Anchor   = 'Top,Left,Right'
    $flow1.WrapContents = $false

    $btnRefresh    = New-Button -Text 'รีเฟรช / ตรวจอินเตอร์เน็ต' -Width 185
    $btnSetPublic  = New-Button -Text 'เลือกเป็นต้นทาง (มีเน็ต)'  -Width 175
    $btnSetPrivate = New-Button -Text 'เลือกเป็นปลายทาง (แชร์ให้)' -Width 180
    $btnClearRole  = New-Button -Text 'ล้างบทบาทการ์ดนี้'        -Width 150
    [void]$flow1.Controls.Add($btnRefresh)
    [void]$flow1.Controls.Add($btnSetPublic)
    [void]$flow1.Controls.Add($btnSetPrivate)
    [void]$flow1.Controls.Add($btnClearRole)
    $script:Form.Controls.Add($flow1)

    $flow2 = New-Object System.Windows.Forms.FlowLayoutPanel
    $flow2.Location = New-Object System.Drawing.Point(12, 398)
    $flow2.Size     = New-Object System.Drawing.Size(840, 42)
    $flow2.Anchor   = 'Top,Left,Right'
    $flow2.WrapContents = $false

    $btnStart   = New-Button -Text '▶ เริ่มแชร์อินเตอร์เน็ต' -Width 190
    $btnStop    = New-Button -Text '■ หยุดแชร์ทั้งหมด'      -Width 165
    $btnAuto    = New-Button -Text 'ตั้งค่าให้ทำงานอัตโนมัติหลังรีสตาร์ท' -Width 255
    $btnNoAuto  = New-Button -Text 'ยกเลิกอัตโนมัติ'        -Width 130
    [void]$flow2.Controls.Add($btnStart)
    [void]$flow2.Controls.Add($btnStop)
    [void]$flow2.Controls.Add($btnAuto)
    [void]$flow2.Controls.Add($btnNoAuto)
    $script:Form.Controls.Add($flow2)

    $script:AllButtons = @($btnRefresh, $btnSetPublic, $btnSetPrivate, $btnClearRole, $btnStart, $btnStop, $btnAuto, $btnNoAuto)

    # --- status line
    $script:StatusLabel = New-Object System.Windows.Forms.Label
    $script:StatusLabel.Location = New-Object System.Drawing.Point(12, 446)
    $script:StatusLabel.Size     = New-Object System.Drawing.Size(840, 24)
    $script:StatusLabel.Anchor   = 'Top,Left,Right'
    $script:Form.Controls.Add($script:StatusLabel)

    # --- log box
    $lblLog = New-Object System.Windows.Forms.Label
    $lblLog.Location = New-Object System.Drawing.Point(12, 474)
    $lblLog.Size     = New-Object System.Drawing.Size(840, 18)
    $lblLog.Text     = 'บันทึกการทำงาน:'
    $lblLog.Anchor   = 'Bottom,Left,Right'
    $script:Form.Controls.Add($lblLog)

    $script:LogBox = New-Object System.Windows.Forms.TextBox
    $script:LogBox.Multiline  = $true
    $script:LogBox.ReadOnly   = $true
    $script:LogBox.ScrollBars = 'Vertical'
    $script:LogBox.WordWrap   = $false
    $script:LogBox.Location   = New-Object System.Drawing.Point(12, 494)
    $script:LogBox.Size       = New-Object System.Drawing.Size(840, 120)
    $script:LogBox.Anchor     = 'Top,Bottom,Left,Right'
    $script:LogBox.Font       = New-Object System.Drawing.Font('Consolas', 9)
    $script:Form.Controls.Add($script:LogBox)

    # ---------------------------------------------------------------- helpers
    function Show-Info {
        param([string]$Message, [string]$Type = 'Information')
        [void][System.Windows.Forms.MessageBox]::Show($script:Form, $Message, 'Share My Internet', 'OK', $Type)
    }
    function Show-Confirm {
        param([string]$Message)
        return ([System.Windows.Forms.MessageBox]::Show($script:Form, $Message, 'ยืนยัน', 'YesNo', 'Question') -eq 'Yes')
    }
    function Set-Busy {
        param([bool]$Busy)
        $script:AllButtons | ForEach-Object { $_.Enabled = -not $Busy }
        $script:Form.Cursor = if ($Busy) { 'WaitCursor' } else { 'Default' }
    }
    function Update-RoleColumn {
        foreach ($it in $script:ListView.Items) {
            $n = $it.Text
            $role = '–'
            if ($script:SelPublic -eq $n) { $role = 'ต้นทาง (Public)' }
            elseif ($script:SelPrivate.Contains($n)) { $role = 'ปลายทาง (Private)' }
            $it.SubItems[5].Text = $role
        }
    }
    function Update-StatusLine {
        $auto = if (Test-AutoTask) { 'เปิดใช้งาน ✔' } else { 'ยังไม่เปิดใช้งาน' }
        $cfgTxt = 'ยังไม่ได้ตั้งค่า'
        $cfg = Read-Config
        if ($cfg -and $cfg.public) {
            $cfgTxt = ("ต้นทาง '{0}' → ปลายทาง: {1}" -f $cfg.public, $(if ($cfg.private.Count) { $cfg.private -join ', ' } else { '(ไม่มี)' }))
        }
        $script:StatusLabel.Text = ("ทำงานอัตโนมัติหลังรีสตาร์ท: {0}   |   ค่าที่บันทึกไว้: {1}" -f $auto, $cfgTxt)
    }
    function Refresh-Grid {
        $rows = Get-AdapterInventory
        $ics  = Get-IcsStateMap

        # ซิงก์บทบาทที่รออนุมัติ = สถานะ ICS จริงในระบบ
        $script:SelPublic  = $null
        $script:SelPrivate = New-Object 'System.Collections.Generic.List[string]'
        foreach ($name in $ics.Keys) {
            if ($ics[$name].Enabled) {
                if ($ics[$name].Type -eq 0) { $script:SelPublic = $name }
                else { $script:SelPrivate.Add($name) }
            }
        }

        $script:ListView.BeginUpdate()
        $script:ListView.Items.Clear()
        $script:AdapterRows.Clear()
        foreach ($r in $rows) {
            $netText = if ($r.HasInternet) { '✔ มี' } elseif ($r.Status -eq 'Up') { '✘ ไม่มี' } else { '–' }
            $ipText  = if ($r.IP) { $r.IP } else { '-' }
            $vals = [string[]]@($r.Name, $r.Description, (Convert-StatusText $r.Status), $ipText, $netText, '–')
            # สร้าง item แล้วเติม SubItems ทีละตัว — ห้ามส่ง array เข้า New-Object ตรง ๆ (PS จะ unroll เป็นหลาย argument แล้วจับ ctor ผิด)
            $it = New-Object System.Windows.Forms.ListViewItem([string]$vals[0])
            for ($ci = 1; $ci -lt $vals.Count; $ci++) { [void]$it.SubItems.Add([string]$vals[$ci]) }
            if ($r.HasInternet) { $it.BackColor = [System.Drawing.Color]::FromArgb(220, 245, 225) }
            elseif ($r.Status -eq 'Up') { $it.BackColor = [System.Drawing.Color]::FromArgb(255, 232, 232) }
            [void]$script:ListView.Items.Add($it)
        }
        $script:ListView.EndUpdate()
        Update-RoleColumn
        Write-Log ("ตรวจพบการ์ด {0} ตัว: {1}" -f $rows.Count, (($rows | ForEach-Object { $_.Name }) -join ', '))

        # แนะนำต้นทางอัตโนมัติ ถ้ายังไม่มีการแชร์ในระบบและยังไม่ได้เลือก
        if (-not $script:SelPublic) {
            $candidate = $rows | Where-Object { $_.HasInternet } | Select-Object -First 1
            if ($candidate) {
                $script:SelPublic = $candidate.Name
                Update-RoleColumn
                Write-Log ("แนะนำ: เลือก '{0}' เป็นต้นทางให้อัตโนมัติ (กด 'เลือกเป็นต้นทาง' เพื่อเปลี่ยนได้)" -f $candidate.Name)
            }
        }
        Update-StatusLine
    }
    function Get-SelectedAdapterName {
        if ($script:ListView.SelectedItems.Count -eq 0) { return $null }
        return $script:ListView.SelectedItems[0].Text
    }

    # ---------------------------------------------------------------- event handlers
    $btnRefresh.Add_Click({
        try { Refresh-Grid } catch { Write-Log ("โหลดรายการการ์ดไม่สำเร็จ: " + $_.Exception.Message) 'ERROR' }
    })

    $btnSetPublic.Add_Click({
        $name = Get-SelectedAdapterName
        if (-not $name) { Show-Info 'กรุณาเลือกการ์ดในตารางก่อน' 'Warning'; return }
        if ($script:SelPrivate.Contains($name)) { $script:SelPrivate.Remove($name) }
        $script:SelPublic = $name
        Update-RoleColumn
        Write-Log ("เลือก '" + $name + "' เป็นต้นทาง (Public) — อินเตอร์เน็ตจะออกจากการ์ดนี้")
    })

    $btnSetPrivate.Add_Click({
        $name = Get-SelectedAdapterName
        if (-not $name) { Show-Info 'กรุณาเลือกการ์ดในตารางก่อน' 'Warning'; return }
        if ($script:SelPublic -eq $name) { Show-Info ("การ์ด '{0}' ถูกตั้งเป็นต้นทางอยู่ — ต้นทางกับปลายทางต้องเป็นการ์ดคนละตัว" -f $name) 'Warning'; return }
        if (-not $script:SelPrivate.Contains($name)) { $script:SelPrivate.Add($name) }
        Update-RoleColumn
        Write-Log ("เลือก '" + $name + "' เป็นปลายทาง (Private) — จะปล่อยอินเตอร์เน็ตผ่านการ์ดนี้")
    })

    $btnClearRole.Add_Click({
        $name = Get-SelectedAdapterName
        if (-not $name) { Show-Info 'กรุณาเลือกการ์ดในตารางก่อน' 'Warning'; return }
        if ($script:SelPublic -eq $name) { $script:SelPublic = $null }
        $script:SelPrivate.Remove($name) | Out-Null
        Update-RoleColumn
        Write-Log ("ล้างบทบาทของ '" + $name + "' แล้ว (ยังไม่ได้เปลี่ยนระบบจริงจนกดเริ่มแชร์)")
    })

    $btnStart.Add_Click({
        try {
            Set-Busy $true
            if (-not $script:SelPublic) { Show-Info 'ยังไม่ได้เลือกการ์ดต้นทาง (Public)' 'Warning'; return }
            if ($script:SelPrivate.Count -eq 0) { Show-Info "ยังไม่ได้เลือกการ์ดปลายทาง (Private)`nเลือกการ์ดที่จะปล่อยเน็ตให้ก่อน แล้วกด 'เลือกเป็นปลายทาง'" 'Warning'; return }

            $rows = Get-AdapterInventory
            foreach ($n in $script:SelPrivate) {
                $r = $rows | Where-Object { $_.Name -eq $n } | Select-Object -First 1
                if ($r -and $r.Status -eq 'Up' -and $r.IP -and ($r.IP -notlike '192.168.137.*')) {
                    Write-Log ("หมายเหตุ: ICS จะเปลี่ยน IP ของ '" + $n + "' เป็น 192.168.137.1 (เดิม " + $r.IP + ") อุปกรณ์ที่ต่อกับการ์ดนี้ควรตั้งรับ IP อัตโนมัติ (DHCP)") 'WARN'
                }
            }

            Write-Log 'กำลังเปิดการแชร์อินเตอร์เน็ต...'
            $null = Invoke-ApplySharing -PublicAdapter $script:SelPublic -PrivateAdapters $script:SelPrivate.ToArray()

            $cfg = Read-Config
            $auto = if ($cfg) { [bool]$cfg.autoStart } else { $false }
            Save-Config -PublicAdapter $script:SelPublic -PrivateAdapters $script:SelPrivate.ToArray() -AutoStart $auto

            Write-Log 'เปิดการแชร์สำเร็จ ✔'
            Show-Info ("เปิดการแชร์สำเร็จ!`nต้นทาง: {0}`nปลายทาง: {1}`n`nตรวจสอบได้ที่ Control Panel → Network Connections → คลิกขวาที่การ์ด → Properties → แท็บ Sharing" -f $script:SelPublic, ($script:SelPrivate -join ', ')) 'Information'
        } catch {
            Write-Log ("เกิดข้อผิดพลาด: " + $_.Exception.Message) 'ERROR'
            Show-Info ("เปิดการแชร์ไม่สำเร็จ:`n" + $_.Exception.Message) 'Error'
        } finally {
            Set-Busy $false
            Refresh-Grid
        }
    })

    $btnStop.Add_Click({
        if (-not (Show-Confirm 'หยุดการแชร์อินเตอร์เน็ตทุกการ์ด?')) { return }
        try {
            Set-Busy $true
            $null = Invoke-DisableAllSharing
            $cfg = Read-Config
            if ($cfg) { Save-Config -PublicAdapter $cfg.public -PrivateAdapters $cfg.private -AutoStart $false }
            Write-Log 'หยุดการแชร์ทั้งหมดแล้ว (หลังรีสตาร์ทจะไม่เปิดแชร์อัตโนมัติ — ถ้าต้องการถอน task ให้กดปุ่มยกเลิกอัตโนมัติ)'
        } catch {
            Write-Log ("เกิดข้อผิดพลาด: " + $_.Exception.Message) 'ERROR'
            Show-Info ("หยุดการแชร์ไม่สำเร็จ:`n" + $_.Exception.Message) 'Error'
        } finally {
            Set-Busy $false
            Refresh-Grid
        }
    })

    $btnAuto.Add_Click({
        try {
            Set-Busy $true
            if (-not $script:SelPublic) { Show-Info 'ยังไม่ได้เลือกการ์ดต้นทาง (Public)' 'Warning'; return }
            if ($script:SelPrivate.Count -eq 0) { Show-Info 'ยังไม่ได้เลือกการ์ดปลายทาง (Private)' 'Warning'; return }

            if (-not (Show-Confirm ("ตั้งค่าให้แชร์อัตโนมัติหลังรีสตาร์ท Windows?`n`nต้นทาง: {0}`nปลายทาง: {1}`n`nระบบจะ: ① บันทึกค่านี้ ② สร้าง Scheduled Task ตอน log on ③ ตั้งบริการ ICS เปิดอัตโนมัติ ④ เปิดการแชร์ทันที" -f $script:SelPublic, ($script:SelPrivate -join ', ')))) { return }

            Write-Log 'กำลังตั้งค่าให้ทำงานอัตโนมัติหลังรีสตาร์ท...'
            Save-Config -PublicAdapter $script:SelPublic -PrivateAdapters $script:SelPrivate.ToArray() -AutoStart $true
            Register-AutoTask
            Write-Log ("สร้าง Scheduled Task '{0}' แล้ว" -f $script:TaskName)

            $null = Invoke-ApplySharing -PublicAdapter $script:SelPublic -PrivateAdapters $script:SelPrivate.ToArray()
            Write-Log 'ตั้งค่าอัตโนมัติสำเร็จ ✔ — หลังรีสตาร์ทเครื่อง โปรแกรมจะกลับมาแชร์แบบนี้ให้เอง'
            Show-Info "ตั้งค่าให้ทำงานอัตโนมัติหลังรีสตาร์ทสำเร็จ!`n`nครั้งหน้าเปิดเครื่อง ระบบจะเปิดแชร์ตามค่านี้ให้เอง (ดูผลการทำงานได้ที่ไฟล์ apply.log)" 'Information'
        } catch {
            Write-Log ("เกิดข้อผิดพลาด: " + $_.Exception.Message) 'ERROR'
            Show-Info ("ตั้งค่าอัตโนมัติไม่สำเร็จ:`n" + $_.Exception.Message) 'Error'
        } finally {
            Set-Busy $false
            Refresh-Grid
        }
    })

    $btnNoAuto.Add_Click({
        try {
            Set-Busy $true
            if (-not (Test-AutoTask)) {
                Show-Info 'ยังไม่ได้ตั้งค่าให้ทำงานอัตโนมัติอยู่แล้ว' 'Information'
                return
            }
            if (-not (Show-Confirm "ยกเลิกการทำงานอัตโนมัติหลังรีสตาร์ท?`n(การแชร์ที่เปิดอยู่จะยังไม่ถูกปิด)")) { return }
            Unregister-AutoTask
            $cfg = Read-Config
            if ($cfg) { Save-Config -PublicAdapter $cfg.public -PrivateAdapters $cfg.private -AutoStart $false }
            Write-Log 'ยกเลิกการทำงานอัตโนมัติหลังรีสตาร์ทแล้ว ✔'
            Show-Info 'ยกเลิกอัตโนมัติเรียบร้อย' 'Information'
        } catch {
            Write-Log ("เกิดข้อผิดพลาด: " + $_.Exception.Message) 'ERROR'
            Show-Info ("ยกเลิกอัตโนมัติไม่สำเร็จ:`n" + $_.Exception.Message) 'Error'
        } finally {
            Set-Busy $false
            Update-StatusLine
        }
    })

    # ---------------------------------------------------------------- start
    $script:Form.Add_Shown({
        $script:Form.Activate()
        try { Refresh-Grid } catch { Write-Log ("โหลดรายการการ์ดไม่สำเร็จ: " + $_.Exception.Message) 'ERROR' }
    })
    Write-Log 'ยินดีต้อนรับ — กดปุ่ม "รีเฟรช / ตรวจอินเตอร์เน็ต" เพื่อเริ่มต้น'
    [void]$script:Form.ShowDialog()
    $script:Form.Dispose()
}

# ================================================================== dispatch
if ($LoadFunctionsOnly) { return }

if ($TestConfig) {
    $null = Start-ConfigTest
    exit 0
}

if ($ConsoleCheck) {
    Show-ConsoleCheck
    exit 0
}

if ($ApplySaved) {
    $script:IsHeadless = $true
    $exitCode = Start-HeadlessApply
    exit $exitCode
}

# --- GUI: self-elevate ถ้ายังไม่ได้รันแบบ admin
$identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
$isAdmin   = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    try {
        $elevArgs = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f $PSCommandPath
        Start-Process -FilePath 'powershell.exe' -ArgumentList $elevArgs -Verb RunAs | Out-Null
        exit 0
    } catch {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            [void][System.Windows.Forms.MessageBox]::Show('ยกเลิกการขอสิทธิ์ admin — โปรแกรมต้องรันแบบ administrator จึงจะตั้งค่าการแชร์ได้', 'Share My Internet', 'OK', 'Warning')
        } catch { }
        exit 1
    }
}

try {
    Show-Gui
} catch {
    $crashLog = Join-Path $script:ScriptDir 'gui-crash.log'
    $line = "[{0}] FATAL: {1}`n{2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $_.Exception.Message, $_.ScriptStackTrace
    try { Add-Content -Path $crashLog -Value $line -Encoding UTF8 } catch { }
    try {
        Add-Type -AssemblyName System.Windows.Forms
        [void][System.Windows.Forms.MessageBox]::Show(("โปรแกรมเกิดข้อผิดพลาด:`n" + $_.Exception.Message + "`n`nบันทึกรายละเอียดไว้ที่ไฟล์ gui-crash.log"), 'Share My Internet', 'OK', 'Error')
    } catch { }
}
exit 0
