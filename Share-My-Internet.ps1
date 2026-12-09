#Requires -Version 5.1
<#
.SYNOPSIS
    Share My Internet - โปรแกรมแชร์อินเตอร์เน็ตระหว่างการ์ดเครือข่าย (Windows ICS)
.DESCRIPTION
    ตรวจว่าการ์ด LAN/Wi-Fi ตัวไหนมีอินเตอร์เน็ต, ให้เลือกต้นทาง (Public) และปลายทาง (Private)
    และตั้งค่าให้กลับมาแชร์อัตโนมัติหลังรีสตาร์ท Windows ได้
    v1.0.0: tray icon + เฝ้าระวัง/กู้คืนอัตโนมัติ (self-healing), คืนค่า DHCP ตอนหยุดแชร์,
    UI ภาษาไทย/อังกฤษสลับได้
.NOTES
    โหมดการใช้งาน:
    (ไม่มีพารามิเตอร์)  เปิดหน้าจอ GUI (self-elevate เป็น admin)
    -Tray               โหมด tray (ไม่แสดงหน้าต่าง): ใช้ค่าที่บันทึกไว้ + เฝ้าระวัง/กู้คืนต่อเนื่อง
                        (Scheduled Task ตอน log on รันโหมดนี้)
    -ApplySaved         โหมดเงียบ: อ่าน config.json แล้ว re-apply ครั้งเดียวแล้วจบ (โหมดเก่า เก็บไว้เพื่อความเข้ากันได้)
    -ConsoleCheck        แสดงสถานะการ์ด/อินเตอร์เน็ต/ICS ในหน้าจอ console (สำหรับตรวจสอบ)
    -TestConfig          ทดสอบบันทึก/อ่าน config.json (ใช้ไฟล์ชั่วคราว)
#>
param(
    [switch]$ApplySaved,
    [switch]$ConsoleCheck,
    [switch]$TestConfig,
    [switch]$LoadFunctionsOnly,
    [switch]$Tray
)

# ------------------------------------------------------------------ paths / constants
$script:ScriptPath    = $PSCommandPath
$script:ScriptDir     = $PSScriptRoot
if (-not $script:ScriptDir) { $script:ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path }
$script:ConfigPath    = Join-Path $script:ScriptDir 'config.json'
$script:ApplyLogPath  = Join-Path $script:ScriptDir 'apply.log'
$script:TaskName      = 'ShareMyInternet-AutoApply'
$script:Version       = '1.0.2'
$script:RepoUrl       = 'https://github.com/NarDecH/Share_My_Internet'

$script:IsHeadless = $false
$script:LogToFile  = $false   # โหมด tray: เขียน log ลงไฟล์เสมอ (ก่อนหน้าต่าง/log box จะถูกสร้าง)
$script:LogBox     = $null

# ------------------------------------------------------------------ language
$script:Lang = 'th'
$script:Strings = @{
    titleSuffix    = @{ th = 'แชร์อินเตอร์เน็ต LAN/Wi-Fi';                    en = 'LAN/Wi-Fi Internet Sharing' }
    hint1          = @{ th = "① กด 'รีเฟรช/ตรวจอินเตอร์เน็ต' → ② เลือกการ์ดในตาราง → ③ ตั้งเป็นต้นทาง/ปลายทาง → ④ กดเริ่มแชร์"; en = "① Click 'Refresh / Check internet' → ② Pick an adapter in the table → ③ Set as source/target → ④ Click Start sharing" }
    hint2          = @{ th = 'ต้นทาง (Public) = การ์ดที่มีอินเตอร์เน็ต 1 การ์ด  |  ปลายทาง (Private) = การ์ดที่จะปล่อยเน็ตให้ (เลือกได้หลายการ์ด)'; en = 'Source (Public) = the single adapter with internet  |  Target (Private) = adapter(s) to share internet to' }
    colCard        = @{ th = 'การ์ดเครือข่าย';   en = 'Adapter' }
    colDevice      = @{ th = 'อุปกรณ์';         en = 'Device' }
    colStatus      = @{ th = 'สถานะ';           en = 'Status' }
    colIP          = @{ th = 'IP Address';      en = 'IP Address' }
    colNet         = @{ th = 'อินเตอร์เน็ต';     en = 'Internet' }
    colRole        = @{ th = 'บทบาทแชร์';       en = 'Sharing role' }
    stUp           = @{ th = 'เชื่อมต่อแล้ว';     en = 'Connected' }
    stDisc         = @{ th = 'ไม่ได้เชื่อมต่อ';   en = 'Disconnected' }
    stDisabled     = @{ th = 'ปิดใช้งาน';        en = 'Disabled' }
    stNotPresent   = @{ th = 'ไม่มีอุปกรณ์';      en = 'Not present' }
    netYes         = @{ th = '✔ มี';             en = '✔ Yes' }
    netNo          = @{ th = '✘ ไม่มี';           en = '✘ No' }
    netNA          = @{ th = '–';               en = '–' }
    rolePublic     = @{ th = 'ต้นทาง (Public)';  en = 'Source (Public)' }
    rolePrivate    = @{ th = 'ปลายทาง (Private)'; en = 'Target (Private)' }
    roleNone       = @{ th = '–';               en = '–' }
    btnRefresh     = @{ th = 'รีเฟรช / ตรวจอินเตอร์เน็ต';      en = 'Refresh / Check internet' }
    btnSetPublic   = @{ th = 'เลือกเป็นต้นทาง (มีเน็ต)';       en = 'Set as source (has internet)' }
    btnSetPrivate  = @{ th = 'เลือกเป็นปลายทาง (แชร์ให้)';    en = 'Set as target (share to)' }
    btnClearRole   = @{ th = 'ล้างบทบาทการ์ดนี้';            en = 'Clear this adapter role' }
    btnStart       = @{ th = '▶ เริ่มแชร์อินเตอร์เน็ต';        en = '▶ Start sharing' }
    btnStop        = @{ th = '■ หยุดแชร์ทั้งหมด';             en = '■ Stop all sharing' }
    btnAuto        = @{ th = 'ตั้งค่าให้ทำงานอัตโนมัติหลังรีสตาร์ท'; en = 'Enable auto-restore after reboot' }
    btnNoAuto      = @{ th = 'ยกเลิกอัตโนมัติ';               en = 'Disable auto-restore' }
    btnOpenLog     = @{ th = 'เปิดไฟล์ log';                  en = 'Open log file' }
    btnOpenNcpa    = @{ th = 'เปิด Network Connections';      en = 'Open Network Connections' }
    btnAbout       = @{ th = 'เกี่ยวกับ / About';              en = 'About' }
    lblLog         = @{ th = 'บันทึกการทำงาน:';              en = 'Activity log:' }
    autoOn         = @{ th = 'ทำงานอัตโนมัติหลังรีสตาร์ท: เปิดใช้งาน ✔';  en = 'Auto-restore after reboot: enabled ✔' }
    autoOff        = @{ th = 'ทำงานอัตโนมัติหลังรีสตาร์ท: ยังไม่เปิดใช้งาน'; en = 'Auto-restore after reboot: not enabled' }
    savedLabel     = @{ th = 'ค่าที่บันทึกไว้';                en = 'Saved config' }
    notSet         = @{ th = 'ยังไม่ได้ตั้งค่า';               en = 'not configured' }
    savedSrc       = @{ th = 'ต้นทาง';                       en = 'Source' }
    savedTgt       = @{ th = 'ปลายทาง';                      en = 'Targets' }
    savedNone      = @{ th = '(ไม่มี)';                       en = '(none)' }
    msgSelectFirst = @{ th = 'กรุณาเลือกการ์ดในตารางก่อน';     en = 'Please select an adapter in the table first' }
    msgCantBoth    = @{ th = "การ์ด '{0}' ถูกตั้งเป็นต้นทางอยู่ — ต้นทางกับปลายทางต้องเป็นการ์ดคนละตัว"; en = "Adapter '{0}' is already the source — source and target must be different adapters" }
    msgNoSource    = @{ th = 'ยังไม่ได้เลือกการ์ดต้นทาง (Public)'; en = 'No source (Public) adapter selected' }
    msgNoTarget    = @{ th = "ยังไม่ได้เลือกการ์ดปลายทาง (Private)`nเลือกการ์ดที่จะปล่อยเน็ตให้ก่อน แล้วกด 'เลือกเป็นปลายทาง'"; en = "No target (Private) adapter selected.`nPick an adapter to share to, then click 'Set as target'" }
    msgStartOk     = @{ th = "เปิดการแชร์สำเร็จ!`nต้นทาง: {0}`nปลายทาง: {1}`n`nตรวจสอบได้ที่ Control Panel → Network Connections → คลิกขวาที่การ์ด → Properties → แท็บ Sharing"; en = "Sharing enabled!`nSource: {0}`nTargets: {1}`n`nVerify at Control Panel → Network Connections → adapter Properties → Sharing tab" }
    msgStopConfirm = @{ th = 'หยุดการแชร์อินเตอร์เน็ตทุกการ์ด? (และคืนค่า IP เดิมให้การ์ดปลายทางที่เคยรับ DHCP อัตโนมัติ)'; en = 'Stop sharing on all adapters? (Also restores saved IP settings of target adapters)' }
    msgRemoveAutoAsk = @{ th = "โหมดอัตโนมัติ (Scheduled Task) เปิดใช้งานอยู่`n`nลบโหมดอัตโนมัติด้วยหรือไม่?`n`nใช่ = ลบ task และปิด autoStart (หลังรีสตาร์ทจะไม่แชร์เอง)`nไม่ = เก็บ task ไว้ (หลังรีสตาร์ทจะแชร์เองอีกครั้ง)"; en = "Auto-restore (Scheduled Task) is enabled.`n`nRemove it too?`n`nYes = delete the task and turn autoStart off (no sharing after reboot)`nNo = keep the task (sharing starts again after reboot)" }
    msgAutoConfirm = @{ th = "ตั้งค่าให้แชร์อัตโนมัติหลังรีสตาร์ท Windows?`n`nต้นทาง: {0}`nปลายทาง: {1}`n`nระบบจะ: ① บันทึกค่านี้ ② สร้าง Scheduled Task ตอน log on ③ ตั้งบริการ ICS เปิดอัตโนมัติ ④ เปิดการแชร์ทันที"; en = "Enable auto-restore after Windows reboot?`n`nSource: {0}`nTargets: {1}`n`nThis will: ① Save this config ② Create a logon Scheduled Task ③ Set ICS service to automatic ④ Enable sharing now" }
    msgAutoOk      = @{ th = "ตั้งค่าให้ทำงานอัตโนมัติหลังรีสตาร์ทสำเร็จ!`n`nครั้งหน้าเปิดเครื่อง ระบบจะเปิดแชร์ตามค่านี้ให้เอง + มีไอคอนที่ tray คอยเฝ้าระวัง`n(ดูผลการทำงานได้ที่ไฟล์ apply.log)"; en = "Auto-restore after reboot enabled!`n`nNext boot: sharing resumes automatically + a tray icon keeps watching.`n(See apply.log for details)" }
    msgNoAutoNone  = @{ th = 'ยังไม่ได้ตั้งค่าให้ทำงานอัตโนมัติอยู่แล้ว'; en = 'Auto-restore is not enabled yet' }
    msgNoAutoConfirm = @{ th = "ยกเลิกการทำงานอัตโนมัติหลังรีสตาร์ท?`n(การแชร์ที่เปิดอยู่จะยังไม่ถูกปิด)"; en = "Disable auto-restore after reboot?`n(Active sharing will NOT be stopped)" }
    msgNoAutoOk    = @{ th = 'ยกเลิกการทำงานอัตโนมัติหลังรีสตาร์ทแล้ว ✔'; en = 'Auto-restore disabled ✔' }
    msgOpenFail    = @{ th = "เปิดไม่สำเร็จ:`n{0}"; en = "Failed to open:`n{0}" }
    msgUacCancel   = @{ th = 'ยกเลิกการขอสิทธิ์ admin — โปรแกรมต้องรันแบบ administrator จึงจะตั้งค่าการแชร์ได้'; en = 'UAC cancelled — this program must run as administrator to configure sharing.' }
    msgCrash       = @{ th = "โปรแกรมเกิดข้อผิดพลาด:`n{0}`n`nบันทึกรายละเอียดไว้ที่ไฟล์ gui-crash.log"; en = "Unexpected error:`n{0}`n`nDetails saved to gui-crash.log" }
    aboutBody      = @{ th = "Share My Internet v{0}`nโปรแกรมแชร์อินเตอร์เน็ตระหว่างการ์ดเครือข่าย (Windows ICS)`n`nGitHub: github.com/NarDecH/Share_My_Internet`nLicense: MIT"; en = "Share My Internet v{0}`nShare internet between network adapters (Windows ICS)`n`nGitHub: github.com/NarDecH/Share_My_Internet`nLicense: MIT" }
    trayOpen       = @{ th = 'เปิดหน้าต่างหลัก';               en = 'Open main window' }
    trayStart      = @{ th = 'เริ่มแชร์ตามค่าที่บันทึกไว้';      en = 'Start sharing (saved config)' }
    trayStop       = @{ th = 'หยุดแชร์ทั้งหมด';                en = 'Stop all sharing' }
    trayExit       = @{ th = 'ออกจากโปรแกรม';                en = 'Exit' }
    trayOn         = @{ th = 'กำลังแชร์';                     en = 'Sharing' }
    trayOff        = @{ th = 'ไม่ได้แชร์';                    en = 'Not sharing' }
    balloonHideTitle  = @{ th = 'ยังทำงานอยู่';                en = 'Still running' }
    balloonHide       = @{ th = 'โปรแกรมถูกย่อไปที่ tray และจะคอยเฝ้าระวัง/กู้คืนการแชร์ให้อัตโนมัติ — คลิกขวาที่ไอคอนเพื่อออกจากโปรแกรม'; en = 'Minimized to tray — still watching and auto-restoring sharing. Right-click the icon to exit.' }
    balloonReappliedTitle = @{ th = 'กู้คืนการแชร์แล้ว ✔';       en = 'Sharing restored ✔' }
    balloonReapplied  = @{ th = 'ตรวจพบการเปลี่ยนแปลงเครือข่าย — เปิดแชร์ตามค่าที่บันทึกไว้ให้เรียบร้อย'; en = 'Network change detected — sharing re-applied from saved config.' }
    balloonHintTitle  = @{ th = 'ไอคอนอยู่ที่ถาดระบบ';        en = 'The icon is in the system tray' }
    balloonHint       = @{ th = 'Windows 11 ซ่อนไอคอนใหม่ไว้ในช่อง "ซ่อนไอคอน" — กดลูกศรข้างนาฬิกา หรือปักหมุดไอคอนนี้ไว้ที่ taskbar'; en = 'Windows 11 hides a new icon under "Show hidden icons" (the arrow near the clock). Pin the icon to keep it visible.' }
    msgSingleInstance = @{ th = 'โปรแกรมทำงานอยู่แล้ว — เปิดหน้าต่างจากไอคอนถาดระบบ (หรือไอคอนในช่องซ่อนไอคอน)'; en = 'The program is already running — open its window from the tray icon (or from the hidden-icons pane).' }
    msgStaticTarget   = @{ th = "การ์ดปลายทางมี IP ตั้งไว้ตายตัว:`n{0}`n`nICS จะเปลี่ยนเป็น 192.168.137.1 และคืนค่าเดิมให้เมื่อกดหยุด (ถ้ามีข้อมูลสำรองอยู่)`n`nดำเนินการต่อหรือไม่?"; en = "Target adapter(s) have a fixed IP:`n{0}`n`nICS will change it to 192.168.137.1 and restore it when you stop (if a backup exists).`n`nContinue?" }
    watchReapply   = @{ th = 'ตรวจพบการเปลี่ยนแปลง — กู้คืนการแชร์ตามค่าที่บันทึกไว้'; en = 'Change detected — re-applying saved sharing config' }
    applyFailTitle = @{ th = 'เปิดการแชร์ไม่สำเร็จ';            en = 'Failed to enable sharing' }
    stopFailTitle  = @{ th = 'หยุดการแชร์ไม่สำเร็จ';           en = 'Failed to stop sharing' }
    autoFailTitle  = @{ th = 'ตั้งค่าอัตโนมัติไม่สำเร็จ';        en = 'Failed to set up auto-restore' }
    noAutoFailTitle = @{ th = 'ยกเลิกอัตโนมัติไม่สำเร็จ';        en = 'Failed to disable auto-restore' }
}

function L {
    param([string]$Key)
    $entry = $script:Strings[$Key]
    if (-not $entry) { return $Key }
    $val = $entry[$script:Lang]
    if (-not $val) { $val = $entry['th'] }
    return $val
}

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
    # บันทึกลง apply.log ทุกโหมด (รวมหน้าจอ GUI) เพื่อให้ย้อนดูสาเหตุได้
    Add-FileLogLine -Line $line
    if ($script:IsHeadless -or $script:LogToFile) {
        Write-Host $line
        if ($script:LogBox) {
            $null = $script:LogBox.AppendText($line + [Environment]::NewLine)
            $script:LogBox.SelectionStart = $script:LogBox.TextLength
            $script:LogBox.ScrollToCaret()
        }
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

# ------------------------------------------------------------------ helpers
function Test-Elevated {
    $identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# ------------------------------------------------------------------ single instance
# กันเปิดซ้อน: ถ้ามีสองตัว แต่ละตัวมี watcher ที่แย่งกันเปิด/ปิด ICS
$script:MutexName     = 'Global\ShareMyInternet-SingleInstance'
$script:ShowEventName = 'Global\ShareMyInternet-ShowWindow'

function Enter-SingleInstance {
    param([switch]$SignalExisting)
    $created = $false
    $mutex = New-Object System.Threading.Mutex($true, $script:MutexName, [ref]$created)
    if ($created) { return $mutex }
    $mutex.Dispose()
    if ($SignalExisting) {
        # ตัวที่รันอยู่เปิดหน้าต่างให้ (watcher ของมันเช็ค event นี้ทุก 10 วินาที)
        try {
            $ev = [System.Threading.EventWaitHandle]::OpenExisting($script:ShowEventName)
            [void]$ev.Set()
            $ev.Dispose()
        } catch { }
    }
    return $null
}

$script:JsonEsc = { param($s) ([string]$s) -replace '\\', '\\' -replace '"', '\"' }

# mini JSON serializer สำหรับโครงสร้าง hashtable ที่โปรแกรมนี้ใช้ (hashtable / bool / int / string / string[])
function ConvertTo-SmiJson {
    param($Value)
    if ($Value -is [System.Collections.IDictionary]) {
        $parts = @()
        foreach ($k in $Value.Keys) {
            $parts += ('"{0}": {1}' -f (& $script:JsonEsc ([string]$k)), (ConvertTo-SmiJson $Value[$k]))
        }
        return '{' + ($parts -join ', ') + '}'
    }
    if ($Value -is [bool]) { return $(if ($Value) { 'true' } else { 'false' }) }
    if ($Value -is [int] -or $Value -is [long]) { return [string]$Value }
    if ($Value -is [System.Collections.IEnumerable] -and -not ($Value -is [string])) {
        $items = @()
        foreach ($v in $Value) { $items += (ConvertTo-SmiJson $v) }
        return '[' + ($items -join ', ') + ']'
    }
    return '"' + (& $script:JsonEsc ([string]$Value)) + '"'
}

function ConvertTo-Hashtable {
    param($Obj)
    if ($null -eq $Obj) { return $Obj }
    if ($Obj -is [System.Collections.IDictionary]) {
        $h = @{}
        foreach ($k in $Obj.Keys) { $h[$k] = ConvertTo-Hashtable $Obj[$k] }
        return $h
    }
    if ($Obj -is [PSCustomObject]) {
        $h = @{}
        foreach ($p in $Obj.PSObject.Properties) { $h[$p.Name] = ConvertTo-Hashtable $p.Value }
        return $h
    }
    if ($Obj -is [System.Collections.IEnumerable] -and -not ($Obj -is [string])) {
        return @($Obj | ForEach-Object { ConvertTo-Hashtable $_ })
    }
    return $Obj
}

# ------------------------------------------------------------------ config
function Save-Config {
    param(
        [string]$PublicAdapter,
        [string[]]$PrivateAdapters,
        [bool]$AutoStart,
        [string]$Lang,
        $IpBackup,
        [bool]$TrayHint
    )
    $old = Read-Config
    if (-not $Lang) { $Lang = if ($old -and $old.lang) { [string]$old.lang } else { $script:Lang } }
    if (-not $IpBackup) { $IpBackup = if ($old -and $old.ipBackup) { $old.ipBackup } else { @{} } }
    $ipb = ConvertTo-Hashtable $IpBackup
    # คงค่าธง "เคยบอกเรื่องไอคอน tray แล้ว" ไว้ เว้นแต่ผู้เรียกส่งมาเอง
    $hint = [bool]($old -and $old.trayHint)
    if ($PSBoundParameters.ContainsKey('TrayHint')) { $hint = $TrayHint }

    $esc = $script:JsonEsc
    $privParts = @($PrivateAdapters | Where-Object { $_ }) | ForEach-Object { '"' + (& $esc $_) + '"' }
    $privJson  = $privParts -join ', '
    $auto      = if ($AutoStart) { 'true' } else { 'false' }
    $stamp     = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $hintJson  = if ($hint) { 'true' } else { 'false' }
    $json = "{`n  `"public`": `"$(& $esc $PublicAdapter)`",`n  `"private`": [$privJson],`n  `"autoStart`": $auto,`n  `"lang`": `"$(& $esc $Lang)`",`n  `"ipBackup`": $(ConvertTo-SmiJson $ipb),`n  `"trayHint`": $hintJson,`n  `"updatedAt`": `"$stamp`"`n}"
    Set-Content -Path $script:ConfigPath -Value $json -Encoding UTF8
}

function Read-Config {
    if (-not (Test-Path $script:ConfigPath)) { return $null }
    try {
        $cfg = Get-Content $script:ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($cfg) {
            # รองรับ config รูปแบบเก่า (ไม่มี key ใหม่) — ใช้ Add-Member แทนการ assign ตรง ๆ
            $priv = @($cfg.private | Where-Object { $_ })
            $cfg | Add-Member -NotePropertyName private -NotePropertyValue $priv -Force
            $ipb = @{}
            if ($cfg.PSObject.Properties['ipBackup'] -and $cfg.ipBackup) { $ipb = ConvertTo-Hashtable $cfg.ipBackup }
            $cfg | Add-Member -NotePropertyName ipBackup -NotePropertyValue $ipb -Force
            if (-not ($cfg.PSObject.Properties['lang'])) {
                $cfg | Add-Member -NotePropertyName lang -NotePropertyValue 'th' -Force
            }
            if (-not ($cfg.PSObject.Properties['trayHint'])) {
                $cfg | Add-Member -NotePropertyName trayHint -NotePropertyValue $false -Force
            }
        }
        return $cfg
    } catch {
        Write-Log ("อ่าน config.json ไม่สำเร็จ: " + $_.Exception.Message) 'WARN'
        return $null
    }
}

# ------------------------------------------------------------------ network detection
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
        'Up'           { return (L 'stUp') }
        'Disconnected' { return (L 'stDisc') }
        'Disabled'     { return (L 'stDisabled') }
        'Not Present'  { return (L 'stNotPresent') }
        default        { return $Status }
    }
}

# จำสถานะ IP ของการ์ดก่อนเปิดแชร์ เพื่อคืนค่าตอนหยุดแชร์
function Get-AdapterIpSnapshot {
    param([string]$AdapterName)
    $snap = @{ dhcp = $true; ip = ''; prefix = 0; dns = @() }
    try {
        $ifi = Get-NetIPInterface -InterfaceAlias $AdapterName -AddressFamily IPv4 -ErrorAction Stop | Select-Object -First 1
        $snap.dhcp = ($ifi.Dhcp -eq 'Enabled')
        $ipa = Get-NetIPAddress -InterfaceAlias $AdapterName -AddressFamily IPv4 -ErrorAction SilentlyContinue |
               Where-Object { $_.IPAddress -notlike '169.254.*' -and $_.IPAddress -ne '127.0.0.1' } | Select-Object -First 1
        if ($ipa) { $snap.ip = [string]$ipa.IPAddress; $snap.prefix = [int]$ipa.PrefixLength }
        $dns = @(Get-DnsClientServerAddress -InterfaceAlias $AdapterName -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -ExpandProperty ServerAddresses)
        $snap.dns = $dns
    } catch { }
    return $snap
}

# ทำความสะอาด snapshot ของ IP: ค่าที่ ICS ตั้งเอง (192.168.137.x) หรือค่าที่คืนไม่ได้ (ไม่มี prefix)
# ต้องไม่ถูกใช้เป็น "ค่า IP เดิม" — ถือว่าเดิมเป็น DHCP แทน
function Get-SafeIpSnapshot {
    param($Snapshot)
    if (-not $Snapshot) { return $null }
    $snap = ConvertTo-Hashtable $Snapshot
    $ip = [string]$snap['ip']
    $prefix = 0
    if ($snap['prefix']) { $prefix = [int]$snap['prefix'] }
    $dhcp = $true
    if ($snap.ContainsKey('dhcp')) { $dhcp = [bool]$snap['dhcp'] } elseif ($ip) { $dhcp = $false }   # config เก่าไม่มี key dhcp
    # ค่าที่ ICS ตั้งเอง หรือ static ที่ไม่มี prefix = คืนค่าไม่ได้ → ถือว่าเดิมเป็น DHCP
    if (($ip -like '192.168.137.*') -or ((-not $dhcp) -and (($prefix -lt 1) -or ($prefix -gt 32)))) { $ip = '' }
    if (-not $ip) { $dhcp = $true; $prefix = 0 }
    return @{ dhcp = $dhcp; ip = $ip; prefix = $prefix; dns = @($snap['dns'] | Where-Object { $_ }) }
}

# รวม backup ใหม่กับของเดิม: เก็บค่าเดิมไว้ก่อน (ค่าที่จับได้ใหม่ตอนแชร์อยู่อาจเป็นค่าของ ICS เอง)
function Merge-IpBackup {
    param($Existing, [string[]]$AdapterNames, $Fresh)
    $out = ConvertTo-Hashtable $Existing
    if ($null -eq $out) { $out = @{} }
    foreach ($n in ($AdapterNames | Where-Object { $_ })) {
        $old = Get-SafeIpSnapshot $out[$n]
        if ($old) { $out[$n] = $old; continue }
        $new = Get-SafeIpSnapshot $Fresh[$n]
        if ($new) { $out[$n] = $new }
    }
    return $out
}

# ------------------------------------------------------------------ ICS (Internet Connection Sharing)
function Get-IcsStateMap {
    param([switch]$Quiet)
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
        if (($map.Count -eq 0) -and (-not $Quiet)) {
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

# คืนค่า IP เดิมของการ์ดปลายทางหลังหยุดแชร์ (จาก ipBackup ที่จำไว้ หรือ heuristic)
function Restore-PrivateAdapterIp {
    param([string[]]$AdapterNames, $Config)
    $cfg = if ($PSBoundParameters.ContainsKey('Config')) { $Config } else { Read-Config }
    foreach ($n in ($AdapterNames | Where-Object { $_ })) {
        $snap = $null
        if ($cfg -and $cfg.ipBackup) { $snap = Get-SafeIpSnapshot $cfg.ipBackup.$n }
        if (-not $snap) {
            # heuristic: ถ้าตอนนี้เป็น static 192.168.137.1 แสดงว่า ICS ตั้งให้ → เดิมน่าจะเป็น DHCP
            $ifi = Get-NetIPInterface -InterfaceAlias $n -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
            $ipa = Get-NetIPAddress -InterfaceAlias $n -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                   Where-Object { $_.IPAddress -like '192.168.137.*' } | Select-Object -First 1
            if ($ifi -and ($ifi.Dhcp -ne 'Enabled') -and $ipa) { $snap = @{ dhcp = $true } }
        }
        if (-not $snap) {
            Write-Log "ไม่มีข้อมูลค่า IP เดิมของ '$n' — ข้ามการคืนค่า" 'WARN'
            continue
        }
        try {
            if ([bool]$snap.dhcp) {
                # ลบ IP แบบ static ที่ ICS ใส่ไว้ก่อน แล้วค่อยเปิด DHCP
                Get-NetIPAddress -InterfaceAlias $n -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                    Where-Object { $_.IPAddress -notlike '169.254.*' -and $_.PrefixOrigin -ne 'Dhcp' } |
                    Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
                Set-NetIPInterface -InterfaceAlias $n -AddressFamily IPv4 -Dhcp Enabled -ErrorAction Stop
                Set-DnsClientServerAddress -InterfaceAlias $n -ResetServerAddresses -ErrorAction SilentlyContinue
                Write-Log ("คืนค่า DHCP (รับ IP อัตโนมัติ) ให้ '" + $n + "' แล้ว") 'OK'
            } elseif ($snap.ip) {
                Get-NetIPAddress -InterfaceAlias $n -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                    Where-Object { $_.IPAddress -like '192.168.137.*' -and ($_.IPAddress -ne [string]$snap.ip) } |
                    Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
                Set-NetIPAddress -InterfaceAlias $n -IPAddress ([string]$snap.ip) -PrefixLength ([int]$snap.prefix) -ErrorAction Stop
                if (@($snap.dns).Count -gt 0) {
                    Set-DnsClientServerAddress -InterfaceAlias $n -ServerAddresses @($snap.dns) -ErrorAction SilentlyContinue
                } else {
                    Set-DnsClientServerAddress -InterfaceAlias $n -ResetServerAddresses -ErrorAction SilentlyContinue
                }
                Write-Log ("คืนค่า IP เดิม {0}/{1} ให้ '{2}' แล้ว" -f $snap.ip, $snap.prefix, $n) 'OK'
            }
        } catch {
            Write-Log ("คืนค่า IP ของ '" + $n + "' ไม่สำเร็จ: " + $_.Exception.Message) 'ERROR'
        }
    }
}

# หยุดแชร์ทุกการ์ด + คืนค่า IP ให้การ์ดปลายทาง
function Invoke-StopSharingAndRestore {
    $state = Get-IcsStateMap -Quiet
    $privNow = @()
    foreach ($k in $state.Keys) {
        if ($state[$k].Enabled -and ($state[$k].Type -eq 1)) { $privNow += $k }
    }
    $null = Invoke-DisableAllSharing
    $cfg = Read-Config
    $targets = @($privNow)
    if ($cfg) { $targets = @($targets + @($cfg.private) | Where-Object { $_ } | Select-Object -Unique) }
    Restore-PrivateAdapterIp -AdapterNames $targets -Config $cfg
    # คืน ipBackup ที่ล้างรายการซึ่งกลับมาใช้ DHCP แล้ว (ให้ผู้เรียกบันทึก config ครั้งเดียว)
    if (-not $cfg -or -not $cfg.ipBackup) { return $null }
    $keep = ConvertTo-Hashtable $cfg.ipBackup
    foreach ($n in $targets) {
        if (-not $keep.ContainsKey($n)) { continue }
        $ifi = Get-NetIPInterface -InterfaceAlias $n -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($ifi -and ($ifi.Dhcp -eq 'Enabled')) { $keep.Remove($n) }
    }
    return $keep
}

# ------------------------------------------------------------------ scheduled task (auto-start after reboot)
function Test-AutoTask {
    return ($null -ne (Get-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue))
}

function Register-AutoTask {
    $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $user  = "$env:USERDOMAIN\$env:USERNAME"
    $action    = New-ScheduledTaskAction -Execute $psExe `
                 -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -Tray' -f $script:ScriptPath)
    $trigger   = New-ScheduledTaskTrigger -AtLogOn -User $user
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
    $settings  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
                 -StartWhenAvailable -MultipleInstances IgnoreNew `
                 -ExecutionTimeLimit (New-TimeSpan -Seconds 0) `
                 -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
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
    Write-Host ('=== Share My Internet v{0} — Console Check ===' -f $script:Version)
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
        Write-Host ("config.json: public='{0}', private=[{1}], autoStart={2}, lang={3}" -f $cfg.public, ($cfg.private -join ', '), $cfg.autoStart, $cfg.lang)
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
        $backup = @{ 'Ethernet 2' = @{ dhcp = $true; ip = ''; prefix = 0; dns = @() } }
        Save-Config -PublicAdapter 'Wi-Fi "test" \x' -PrivateAdapters @('Ethernet 2', 'LAN-ทดสอบ') -AutoStart $true -Lang 'en' -IpBackup $backup
        $cfg = Read-Config
        Write-Host ("saved:   public='{0}', private=[{1}], autoStart={2}, lang={3}" -f $cfg.public, ($cfg.private -join ', '), $cfg.autoStart, $cfg.lang)
        Write-Host ("saved:   ipBackup['Ethernet 2'].dhcp={0}" -f $cfg.ipBackup.'Ethernet 2'.dhcp)
        $ok = ($cfg.public -eq 'Wi-Fi "test" \x') -and ($cfg.private.Count -eq 2) -and ($cfg.autoStart -eq $true) -and
              ($cfg.lang -eq 'en') -and ($cfg.ipBackup.'Ethernet 2'.dhcp -eq $true)
        Write-Host ($(if ($ok) { 'PASS' } else { 'FAIL' }) + '  config round-trip (quotes and backslash kept)')

        # ค่า IP ที่ ICS ตั้งเอง (192.168.137.1) ต้องไม่ถูกใช้เป็น "ค่า IP เดิม"
        $safe = Get-SafeIpSnapshot @{ dhcp = $false; ip = '192.168.137.1'; prefix = 24; dns = @() }
        $okIcs = ($safe.dhcp -eq $true) -and (-not $safe.ip) -and ($safe.prefix -eq 0)
        $ok = $ok -and $okIcs
        Write-Host ($(if ($okIcs) { 'PASS' } else { 'FAIL' }) + '  ICS address is not used as the original IP')

        # dns ที่เคยบันทึกเป็น string ว่าง ต้องกลายเป็น array ว่าง
        $safeDns = Get-SafeIpSnapshot @{ dhcp = $false; ip = '192.168.1.50'; prefix = 24; dns = '' }
        $okDns = ($safeDns.dhcp -eq $false) -and ($safeDns.ip -eq '192.168.1.50') -and (@($safeDns.dns).Count -eq 0)
        $ok = $ok -and $okDns
        Write-Host ($(if ($okDns) { 'PASS' } else { 'FAIL' }) + '  empty DNS string is normalised')

        # static ที่ไม่มี prefix ใช้คืนค่าไม่ได้ -> ถือว่าเดิมเป็น DHCP
        $safeNoPrefix = Get-SafeIpSnapshot @{ dhcp = $false; ip = '10.0.0.5'; prefix = 0; dns = @() }
        $okPrefix = ([bool]$safeNoPrefix.dhcp -eq $true)
        $ok = $ok -and $okPrefix
        Write-Host ($(if ($okPrefix) { 'PASS' } else { 'FAIL' }) + '  static IP without prefix falls back to DHCP')

        # merge: ค่าเดิมที่ดีต้องไม่ถูกเขียนทับด้วยค่าที่จับได้ใหม่ (ซึ่งอาจเป็นค่าของ ICS)
        $oldBackup = @{ 'Ethernet 2' = @{ dhcp = $true; ip = ''; prefix = 0; dns = @() } }
        $freshSnap = @{ 'Ethernet 2' = @{ dhcp = $false; ip = '192.168.137.1'; prefix = 24; dns = @() } }
        $merged = Merge-IpBackup -Existing $oldBackup -AdapterNames @('Ethernet 2') -Fresh $freshSnap
        $okMerge = ([bool]$merged['Ethernet 2'].dhcp -eq $true)
        $ok = $ok -and $okMerge
        Write-Host ($(if ($okMerge) { 'PASS' } else { 'FAIL' }) + '  merge keeps the earlier good backup')

        # ค่า trayHint ต้องคงอยู่เมื่อ Save-Config ไม่ได้ระบุมา
        Save-Config -PublicAdapter 'x' -PrivateAdapters @() -AutoStart $false -TrayHint $true
        $cfgHint = Read-Config
        Save-Config -PublicAdapter 'x' -PrivateAdapters @() -AutoStart $false
        $cfgHint2 = Read-Config
        $okHint = ([bool]$cfgHint.trayHint -eq $true) -and ([bool]$cfgHint2.trayHint -eq $true)
        $ok = $ok -and $okHint
        Write-Host ($(if ($okHint) { 'PASS' } else { 'FAIL' }) + '  trayHint survives a later save')

        # config เก่าที่ไม่มี key dhcp แต่มี static IP ต้องคืนค่าแบบ static ได้
        $safeOld = Get-SafeIpSnapshot @{ ip = '10.0.0.9'; prefix = 24; dns = @() }
        $okOld = ([bool]$safeOld.dhcp -eq $false) -and ($safeOld.ip -eq '10.0.0.9') -and ($safeOld.prefix -eq 24)
        $ok = $ok -and $okOld
        Write-Host ($(if ($okOld) { 'PASS' } else { 'FAIL' }) + '  old config without dhcp key keeps its static IP')

        Write-Host ($(if ($ok) { 'RESULT: PASS' } else { 'RESULT: FAIL' }))
        return $ok
    } finally {
        if (Test-Path $script:ConfigPath) { Remove-Item $script:ConfigPath -Force -ErrorAction SilentlyContinue }
    }
}

# ------------------------------------------------------------------ icons (วาดเอง ไม่ใช้ไฟล์ภายนอก)
function New-StateIcon {
    param([bool]$Active, [int]$Size = 32)
    $bmp = New-Object System.Drawing.Bitmap($Size, $Size)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $fill = if ($Active) { [System.Drawing.Color]::FromArgb(39, 174, 96) } else { [System.Drawing.Color]::FromArgb(192, 57, 43) }
    $brush = New-Object System.Drawing.SolidBrush($fill)
    $g.FillEllipse($brush, 2, 2, ($Size - 5), ($Size - 5))
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 3)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $s = $Size
    if ($Active) {
        $g.DrawLine($pen, [int]($s * 0.26), [int]($s * 0.52), [int]($s * 0.44), [int]($s * 0.70))
        $g.DrawLine($pen, [int]($s * 0.44), [int]($s * 0.70), [int]($s * 0.74), [int]($s * 0.34))
    } else {
        $g.DrawLine($pen, [int]($s * 0.30), [int]($s * 0.30), [int]($s * 0.70), [int]($s * 0.70))
        $g.DrawLine($pen, [int]($s * 0.70), [int]($s * 0.30), [int]($s * 0.30), [int]($s * 0.70))
    }
    $pen.Dispose()
    $brush.Dispose()
    $g.Dispose()
    $hicon = $bmp.GetHicon()
    $bmp.Dispose()
    return [System.Drawing.Icon]::FromHandle($hicon)
}

function New-AppIco {
    param([string]$Path, [int]$Size = 32)
    $bmp = New-Object System.Drawing.Bitmap($Size, $Size)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $brush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(39, 174, 96))
    $g.FillEllipse($brush, 2, 2, ($Size - 5), ($Size - 5))
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 4)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $s = $Size
    $g.DrawLine($pen, [int]($s * 0.22), [int]($s * 0.52), [int]($s * 0.42), [int]($s * 0.70))
    $g.DrawLine($pen, [int]($s * 0.42), [int]($s * 0.70), [int]($s * 0.78), [int]($s * 0.32))
    $g.DrawLine($pen, [int]($s * 0.62), [int]($s * 0.32), [int]($s * 0.78), [int]($s * 0.32))
    $g.DrawLine($pen, [int]($s * 0.78), [int]($s * 0.32), [int]($s * 0.78), [int]($s * 0.48))
    $pen.Dispose()
    $brush.Dispose()
    $g.Dispose()

    # เขียนไฟล์ .ico รูปแบบ BMP มาตรฐาน (BITMAPINFOHEADER + XOR BGRA + AND mask)
    # — รองรับทุกที่ ทั้ง Explorer และ System.Drawing.Icon (รูปแบบฝัง PNG จะอ่านไม่ได้บางที่)
    $rect = New-Object System.Drawing.Rectangle(0, 0, $Size, $Size)
    $lockData = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $topDown = New-Object byte[] ($Size * $Size * 4)
    [System.Runtime.InteropServices.Marshal]::Copy($lockData.Scan0, $topDown, 0, $topDown.Length)
    $bmp.UnlockBits($lockData)

    # ICO ต้องการ pixel เรียง bottom-up
    $rowBytes = $Size * 4
    $xor = New-Object byte[] ($Size * $Size * 4)
    for ($row = 0; $row -lt $Size; $row++) {
        [Array]::Copy($topDown, ($row * $rowBytes), $xor, (($Size - 1 - $row) * $rowBytes), $rowBytes)
    }
    $andMask = New-Object byte[] ($Size * $rowBytes / 4)   # 1 bit/pixel — สำหรับ 32px = 128 bytes
    $imgDataLen = 40 + $xor.Length + $andMask.Length

    $fs = [System.IO.File]::Create($Path)
    $bw = New-Object System.IO.BinaryWriter($fs)
    $bw.Write([uint16]0)          # reserved
    $bw.Write([uint16]1)          # type = icon
    $bw.Write([uint16]1)          # image count
    $bw.Write([byte]$Size)        # width
    $bw.Write([byte]$Size)        # height
    $bw.Write([byte]0)            # color count
    $bw.Write([byte]0)            # reserved
    $bw.Write([uint16]1)          # planes
    $bw.Write([uint16]32)         # bit count
    $bw.Write([uint32]$imgDataLen)
    $bw.Write([uint32]22)         # offset = 6 + 16
    # BITMAPINFOHEADER
    $bw.Write([uint32]40)         # biSize
    $bw.Write([int32]$Size)       # biWidth
    $bw.Write([int32]($Size * 2)) # biHeight (XOR + mask)
    $bw.Write([uint16]1)          # biPlanes
    $bw.Write([uint16]32)         # biBitCount
    $bw.Write([uint32]0)          # biCompression = BI_RGB
    $bw.Write([uint32]$xor.Length)  # biSizeImage
    $bw.Write([int32]0); $bw.Write([int32]0); $bw.Write([uint32]0); $bw.Write([uint32]0)
    $bw.Write($xor)
    $bw.Write($andMask)
    $bw.Close()
    $fs.Close()
    $bmp.Dispose()
}

# ================================================================== GUI
function Show-Gui {
    param([switch]$TrayOnly)
    if ($TrayOnly) { $script:LogToFile = $true }

    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    try {
        Add-Type -TypeDefinition 'public static class DpiHelper { [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }' -ErrorAction SilentlyContinue
        [void][DpiHelper]::SetProcessDPIAware()
    } catch { }
    [System.Windows.Forms.Application]::EnableVisualStyles()
    # กันโปรแกรมปิดเงียบ ๆ: error ใน event handler ให้บันทึกลง log แล้วทำงานต่อ
    try {
        [System.Windows.Forms.Application]::SetUnhandledExceptionMode([System.Windows.Forms.UnhandledExceptionMode]::CatchException)
        [System.Windows.Forms.Application]::add_ThreadException({
            param($sender, $args)
            try { Write-Log ("เกิดข้อผิดพลาดในหน้าจอ: " + $args.Exception.Message) 'ERROR' } catch { }
        })
    } catch { }
    # event ให้ตัวที่เปิดซ้อนสั่ง "เปิดหน้าต่าง" กับตัวที่รันอยู่ได้
    try { $script:ShowEvent = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, $script:ShowEventName) }
    catch { $script:ShowEvent = $null }

    $script:Form = New-Object System.Windows.Forms.Form
    $script:Form.Size            = New-Object System.Drawing.Size(880, 700)
    $script:Form.MinimumSize     = $script:Form.Size
    $script:Form.StartPosition   = 'CenterScreen'
    $script:Form.FormBorderStyle = 'FixedDialog'
    $script:Form.MaximizeBox     = $false
    $script:Form.Font            = New-Object System.Drawing.Font('Segoe UI', 9)

    # --- state
    $script:SelPublic    = $null
    $script:SelPrivate   = New-Object 'System.Collections.Generic.List[string]'
    # ตั้งต้นด้วยปลายทางที่บันทึกไว้ (Refresh-Grid จะกรองให้เหลือเฉพาะการ์ดที่มีจริง)
    $initCfg = Read-Config
    if ($initCfg) { foreach ($p in @($initCfg.private)) { if ($p -and -not $script:SelPrivate.Contains([string]$p)) { $script:SelPrivate.Add([string]$p) } } }
    $script:AdapterRows  = @{}
    $script:ReallyExit   = $false
    $script:HideHintShown = $false
    $script:WatcherBusy  = $false
    $script:LastTrayActive = $null

    # --- hint
    $lblHint = New-Object System.Windows.Forms.Label
    $lblHint.Location = New-Object System.Drawing.Point(12, 10)
    $lblHint.Size     = New-Object System.Drawing.Size(840, 36)
    $script:Form.Controls.Add($lblHint)

    # --- adapter list
    $script:ListView = New-Object System.Windows.Forms.ListView
    $script:ListView.View          = 'Details'
    $script:ListView.FullRowSelect = $true
    $script:ListView.MultiSelect   = $false
    $script:ListView.HideSelection = $false
    $script:ListView.Location      = New-Object System.Drawing.Point(12, 52)
    $script:ListView.Size          = New-Object System.Drawing.Size(840, 292)
    $script:ListView.Anchor        = 'Top,Bottom,Left,Right'
    [void]$script:ListView.Columns.Add('การ์ดเครือข่าย', 130)
    [void]$script:ListView.Columns.Add('อุปกรณ์', 230)
    [void]$script:ListView.Columns.Add('สถานะ', 105)
    [void]$script:ListView.Columns.Add('IP Address', 110)
    [void]$script:ListView.Columns.Add('อินเตอร์เน็ต', 90)
    [void]$script:ListView.Columns.Add('บทบาทแชร์', 140)
    $script:Form.Controls.Add($script:ListView)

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

    $btnRefresh    = New-Button -Text '' -Width 185
    $btnSetPublic  = New-Button -Text '' -Width 175
    $btnSetPrivate = New-Button -Text '' -Width 180
    $btnClearRole  = New-Button -Text '' -Width 150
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

    $btnStart   = New-Button -Text '' -Width 190
    $btnStop    = New-Button -Text '' -Width 165
    $btnAuto    = New-Button -Text '' -Width 255
    $btnNoAuto  = New-Button -Text '' -Width 130
    [void]$flow2.Controls.Add($btnStart)
    [void]$flow2.Controls.Add($btnStop)
    [void]$flow2.Controls.Add($btnAuto)
    [void]$flow2.Controls.Add($btnNoAuto)
    $script:Form.Controls.Add($flow2)

    $flow3 = New-Object System.Windows.Forms.FlowLayoutPanel
    $flow3.Location = New-Object System.Drawing.Point(12, 444)
    $flow3.Size     = New-Object System.Drawing.Size(840, 42)
    $flow3.Anchor   = 'Top,Left,Right'
    $flow3.WrapContents = $false

    $btnOpenLog  = New-Button -Text '' -Width 170
    $btnOpenNcpa = New-Button -Text '' -Width 210
    $btnAbout    = New-Button -Text '' -Width 160
    $btnLang     = New-Button -Text '🌐 TH / EN' -Width 110
    [void]$flow3.Controls.Add($btnOpenLog)
    [void]$flow3.Controls.Add($btnOpenNcpa)
    [void]$flow3.Controls.Add($btnAbout)
    [void]$flow3.Controls.Add($btnLang)
    $script:Form.Controls.Add($flow3)

    $script:AllButtons = @($btnRefresh, $btnSetPublic, $btnSetPrivate, $btnClearRole, $btnStart, $btnStop, $btnAuto, $btnNoAuto, $btnOpenLog, $btnOpenNcpa, $btnAbout, $btnLang)

    # --- status line
    $script:StatusLabel = New-Object System.Windows.Forms.Label
    $script:StatusLabel.Location = New-Object System.Drawing.Point(12, 494)
    $script:StatusLabel.Size     = New-Object System.Drawing.Size(840, 24)
    $script:StatusLabel.Anchor   = 'Top,Left,Right'
    $script:Form.Controls.Add($script:StatusLabel)

    # --- log box
    $lblLog = New-Object System.Windows.Forms.Label
    $lblLog.Location = New-Object System.Drawing.Point(12, 522)
    $lblLog.Size     = New-Object System.Drawing.Size(840, 18)
    $lblLog.Anchor   = 'Bottom,Left,Right'
    $script:Form.Controls.Add($lblLog)

    $script:LogBox = New-Object System.Windows.Forms.TextBox
    $script:LogBox.Multiline  = $true
    $script:LogBox.ReadOnly   = $true
    $script:LogBox.ScrollBars = 'Vertical'
    $script:LogBox.WordWrap   = $false
    $script:LogBox.Location   = New-Object System.Drawing.Point(12, 542)
    $script:LogBox.Size       = New-Object System.Drawing.Size(840, 112)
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
    # ถามก่อนลบ Scheduled Task — ใช้ร่วมกันทั้งปุ่มหยุดในหน้าต่างและที่ tray (tray ไม่มีหน้าต่างแม่)
    function Ask-RemoveAutoTask {
        param([switch]$NoOwner)
        $msg = L 'msgRemoveAutoAsk'
        if ($NoOwner) { return ([System.Windows.Forms.MessageBox]::Show($msg, 'ยืนยัน', 'YesNo', 'Question') -eq 'Yes') }
        return (Show-Confirm $msg)
    }
    # บันทึกสถานะ "หยุดแล้ว" ครั้งเดียว: ipBackup ที่ล้างแล้ว + autoStart/task ตามที่ผู้ใช้เลือก
    function Save-StoppedState {
        param($IpBackup, [bool]$KeepAuto = $false)
        try {
            $cfg = Read-Config
            if ($KeepAuto) {
                if ($cfg) { Save-Config -PublicAdapter $cfg.public -PrivateAdapters @($cfg.private) -AutoStart $true -IpBackup $IpBackup }
                Write-Log ("เก็บโหมดอัตโนมัติไว้ตามที่ผู้ใช้เลือก — Scheduled Task '{0}' ยังอยู่ (หลังรีสตาร์ทจะแชร์เองอีก)" -f $script:TaskName)
                return
            }
            if ($cfg) { Save-Config -PublicAdapter $cfg.public -PrivateAdapters @($cfg.private) -AutoStart $false -IpBackup $IpBackup }
            Write-Log 'ปิดการแชร์อัตโนมัติหลังรีสตาร์ทแล้ว (autoStart = false)'
            # ลบ task โดยไม่ต้องเช็คซ้ำ (การเช็คซ้ำทำให้บางครั้งข้ามการลบไปเงียบ ๆ)
            try {
                Unregister-AutoTask
            } catch {
                if (Test-AutoTask) { throw }
                Write-Log ("ไม่มี Scheduled Task '{0}' ที่ต้องลบ" -f $script:TaskName)
                return
            }
            Write-Log ("ลบ Scheduled Task '{0}' แล้ว — เมื่อหยุดแชร์แล้วไม่ต้องมีตัวเปิดอัตโนมัติ" -f $script:TaskName) 'OK'
        } catch {
            Write-Log ("บันทึกสถานะหลังหยุดไม่ครบ: " + $_.Exception.Message) 'ERROR'
        }
    }
    function Set-Busy {
        param([bool]$Busy)
        $script:AllButtons | ForEach-Object { $_.Enabled = -not $Busy }
        $script:Form.Cursor = if ($Busy) { 'WaitCursor' } else { 'Default' }
        $script:WatcherBusy = $Busy
    }
    function Show-Balloon {
        param([string]$Title, [string]$Text)
        try {
            $script:TrayIcon.BalloonTipTitle = $Title
            $script:TrayIcon.BalloonTipText = $Text
            $script:TrayIcon.ShowBalloonTip(4000)
        } catch { }
    }
    function Hide-To-Tray {
        $script:Form.WindowState = 'Minimized'
        $script:Form.ShowInTaskbar = $false
        $script:Form.Opacity = 0
    }
    function Open-MainWindow {
        $script:Form.Opacity = 1
        $script:Form.ShowInTaskbar = $true
        $script:Form.WindowState = 'Normal'
        $script:Form.Activate()
    }
    function Update-RoleColumn {
        foreach ($it in $script:ListView.Items) {
            $n = $it.Text
            $role = L 'roleNone'
            if ($script:SelPublic -eq $n) { $role = L 'rolePublic' }
            elseif ($script:SelPrivate.Contains($n)) { $role = L 'rolePrivate' }
            $it.SubItems[5].Text = $role
        }
    }
    function Update-StatusLine {
        $auto = if (Test-AutoTask) { L 'autoOn' } else { L 'autoOff' }
        $cfgTxt = L 'notSet'
        $cfg = Read-Config
        if ($cfg -and $cfg.public) {
            $tg = if (@($cfg.private).Count) { @($cfg.private) -join ', ' } else { L 'savedNone' }
            $cfgTxt = ("{0} '{1}' → {2}: {3}" -f (L 'savedSrc'), $cfg.public, (L 'savedTgt'), $tg)
        }
        $script:StatusLabel.Text = ('{0}   |   {1}: {2}' -f $auto, (L 'savedLabel'), $cfgTxt)
    }
    function Refresh-Grid {
        $rows = Get-AdapterInventory
        $ics  = Get-IcsStateMap -Quiet

        $icsPub  = $null
        $icsPriv = New-Object 'System.Collections.Generic.List[string]'
        foreach ($name in $ics.Keys) {
            if ($ics[$name].Enabled) {
                if ($ics[$name].Type -eq 0) { $icsPub = $name }
                else { $icsPriv.Add($name) }
            }
        }
        # ถ้าระบบยังไม่แชร์ ให้คงการเลือกที่ผู้ใช้กดไว้ (อย่าล้างตอนรีเฟรชหรือเมื่อเริ่มแชร์ไม่สำเร็จ)
        if ($icsPub -or ($icsPriv.Count -gt 0)) {
            $script:SelPublic = $icsPub
            $script:SelPrivate = New-Object 'System.Collections.Generic.List[string]'
            foreach ($p in $icsPriv) { $script:SelPrivate.Add($p) }
        } else {
            $names = @($rows | ForEach-Object { $_.Name })
            $keepSel = New-Object 'System.Collections.Generic.List[string]'
            if ($script:SelPrivate) { foreach ($p in $script:SelPrivate) { if ($names -contains $p) { $keepSel.Add($p) } } }
            $script:SelPrivate = $keepSel
            if ($script:SelPublic -and ($names -notcontains $script:SelPublic)) { $script:SelPublic = $null }
        }

        $script:ListView.BeginUpdate()
        $script:ListView.Items.Clear()
        $script:AdapterRows.Clear()
        foreach ($r in $rows) {
            $netText = if ($r.HasInternet) { L 'netYes' } elseif ($r.Status -eq 'Up') { L 'netNo' } else { L 'netNA' }
            $ipText  = if ($r.IP) { $r.IP } else { '-' }
            $vals = [string[]]@($r.Name, $r.Description, (Convert-StatusText $r.Status), $ipText, $netText, (L 'roleNone'))
            $it = New-Object System.Windows.Forms.ListViewItem([string]$vals[0])
            for ($ci = 1; $ci -lt $vals.Count; $ci++) { [void]$it.SubItems.Add([string]$vals[$ci]) }
            if ($r.HasInternet) { $it.BackColor = [System.Drawing.Color]::FromArgb(220, 245, 225) }
            elseif ($r.Status -eq 'Up') { $it.BackColor = [System.Drawing.Color]::FromArgb(255, 232, 232) }
            [void]$script:ListView.Items.Add($it)
        }
        $script:ListView.EndUpdate()
        Update-RoleColumn
        Write-Log ("ตรวจพบการ์ด {0} ตัว: {1}" -f $rows.Count, (($rows | ForEach-Object { $_.Name }) -join ', '))

        if (-not $script:SelPublic) {
            # ใช้ต้นทางที่บันทึกไว้ก่อน (ถ้ามีเน็ตจริง) แล้วจึงเลือกการ์ดแรกที่มีเน็ต
            $savedCfg = Read-Config
            $saved = if ($savedCfg) { [string]$savedCfg.public } else { '' }
            $candidate = $rows | Where-Object { $_.HasInternet -and $saved -and ($_.Name -eq $saved) } | Select-Object -First 1
            if (-not $candidate) { $candidate = $rows | Where-Object { $_.HasInternet } | Select-Object -First 1 }
            if ($candidate) {
                $script:SelPublic = $candidate.Name
                Update-RoleColumn
                Write-Log ("เลือก '{0}' เป็นต้นทาง (กด 'เลือกเป็นต้นทาง' เพื่อเปลี่ยนได้)" -f $candidate.Name)
            }
        }
        Update-StatusLine
    }
    function Get-SelectedAdapterName {
        if ($script:ListView.SelectedItems.Count -eq 0) { return $null }
        return $script:ListView.SelectedItems[0].Text
    }
    function Capture-IpBackup {
        param([string[]]$AdapterNames)
        $fresh = @{}
        foreach ($n in ($AdapterNames | Where-Object { $_ })) {
            $fresh[$n] = Get-AdapterIpSnapshot -AdapterName $n
        }
        $cfg = Read-Config
        $old = @{}
        if ($cfg -and $cfg.ipBackup) { $old = $cfg.ipBackup }
        return (Merge-IpBackup -Existing $old -AdapterNames $AdapterNames -Fresh $fresh)
    }

    # ---------------------------------------------------------------- tray icon + watcher
    # หมายเหตุ: ใช้ ::new() แทน New-Object positional — New-Object ของ type นี้ bind parameter ผิดใน scope นี้
    $script:TrayIcon = [System.Windows.Forms.NotifyIcon]::new()
    $script:TrayIcon.Icon = New-StateIcon -Active $false
    $script:TrayIcon.Visible = $true

    $trayMenu = [System.Windows.Forms.ContextMenuStrip]::new()
    $miOpen  = [System.Windows.Forms.ToolStripMenuItem]::new()
    $miStart = [System.Windows.Forms.ToolStripMenuItem]::new()
    $miStop  = [System.Windows.Forms.ToolStripMenuItem]::new()
    $miExit  = [System.Windows.Forms.ToolStripMenuItem]::new()
    [void]$trayMenu.Items.Add($miOpen)
    [void]$trayMenu.Items.Add($miStart)
    [void]$trayMenu.Items.Add($miStop)
    [void]$trayMenu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    [void]$trayMenu.Items.Add($miExit)
    $script:TrayIcon.ContextMenuStrip = $trayMenu
    $script:TrayIcon.Add_DoubleClick({ Open-MainWindow })

    function Update-TrayState {
        try {
            $state = Get-IcsStateMap -Quiet
            $activePub = $null
            $activePriv = @()
            foreach ($k in $state.Keys) {
                if ($state[$k].Enabled) {
                    if ($state[$k].Type -eq 0) { $activePub = $k }
                    else { $activePriv += $k }
                }
            }
            $active = ($null -ne $activePub) -and ($activePriv.Count -gt 0)
            # เปลี่ยนไอคอนเฉพาะเมื่อสถานะเปลี่ยน (กัน GDI handle leak จากการวาดซ้ำทุก 10 วินาที)
            if ($active -ne $script:LastTrayActive) {
                $script:TrayIcon.Icon = New-StateIcon -Active ([bool]$active)
                $script:LastTrayActive = $active
            }
            $stateWord = if ($active) { L 'trayOn' } else { L 'trayOff' }
            $summary = if ($active) { "$activePub → $($activePriv -join ', ')" } else { "$(L 'savedLabel'): $(L 'notSet')" }
            $tip = 'Share My Internet v{0} — {1}: {2}' -f $script:Version, $stateWord, $summary
            if ($tip.Length -gt 63) { $tip = $tip.Substring(0, 60) + '...' }
            $script:TrayIcon.Text = $tip
        } catch { }
    }

    # watcher: ตรวจทุก 10 วินาที + เมื่อมี event เครือข่ายเปลี่ยน → ถ้า state เพี้ยนจาก config ให้ re-apply
    $watcher = New-Object System.Windows.Forms.Timer
    $watcher.Interval = 10000
    $watcher.Add_Tick({
        try {
            if ($script:WatcherBusy) { return }
            if ($script:ShowEvent -and $script:ShowEvent.WaitOne(0)) { Open-MainWindow }
            Update-TrayState
            if (-not (Test-Elevated)) { return }
            $cfg = Read-Config
            if (-not $cfg -or -not $cfg.autoStart -or -not $cfg.public) { return }
            $state = Get-IcsStateMap -Quiet
            if ($state.Count -eq 0) { return }
            $wantPub = [string]$cfg.public
            $wantPriv = @($cfg.private | Where-Object { $_ })
            $need = $false
            $pubEnabled = $false
            foreach ($k in $state.Keys) {
                if (-not $state[$k].Enabled) { continue }
                if ($state[$k].Type -eq 0) {
                    if ($k -eq $wantPub) { $pubEnabled = $true } else { $need = $true }
                } else {
                    if ($wantPriv -notcontains $k) { $need = $true }
                }
            }
            if (-not $pubEnabled) { $need = $true }
            foreach ($p in $wantPriv) {
                if ($state.ContainsKey($p)) {
                    if (-not $state[$p].Enabled -or ($state[$p].Type -ne 1)) { $need = $true }
                }
            }
            if ($need) {
                $script:WatcherBusy = $true
                try {
                    Write-Log (L 'watchReapply') 'INFO'
                    $null = Invoke-ApplySharing -PublicAdapter $wantPub -PrivateAdapters $wantPriv
                    Show-Balloon (L 'balloonReappliedTitle') (L 'balloonReapplied')
                    Write-Log 'watcher: กู้คืนการแชร์เรียบร้อย ✔' 'OK'
                } catch {
                    Write-Log ('watcher: กู้คืนไม่สำเร็จ: ' + $_.Exception.Message) 'ERROR'
                } finally {
                    $script:WatcherBusy = $false
                    Update-TrayState
                }
            }
        } catch { }
    })
    $watcher.Start()

    # หมายเหตุ: ห้ามผูก NetworkChange event กับ scriptblock ของ PowerShell
    # (เดิมทำแล้วโปรแกรมปิดตัวเองทันทีหลังเปลี่ยน IP เพราะ Windows เรียก scriptblock จาก thread อื่นที่ไม่มี runspace
    #  → PowerShell 5.1 โยน PSInvalidOperationException ที่ ScriptBlock.GetContextFromTLS แล้วปิดโปรแกรม)
    # watcher ตรวจทุก 10 วินาทีอยู่แล้ว จึงไม่ต้องใช้ event นี้

    # ---------------------------------------------------------------- apply language
    function Apply-Language {
        $script:Form.Text = ('Share My Internet v{0} — {1}' -f $script:Version, (L 'titleSuffix'))
        $lblHint.Text = ((L 'hint1') + "`n" + (L 'hint2'))
        $colKeys = @('colCard', 'colDevice', 'colStatus', 'colIP', 'colNet', 'colRole')
        for ($i = 0; $i -lt $colKeys.Count; $i++) { $script:ListView.Columns[$i].Text = L $colKeys[$i] }
        $btnRefresh.Text    = L 'btnRefresh'
        $btnSetPublic.Text  = L 'btnSetPublic'
        $btnSetPrivate.Text = L 'btnSetPrivate'
        $btnClearRole.Text  = L 'btnClearRole'
        $btnStart.Text      = L 'btnStart'
        $btnStop.Text       = L 'btnStop'
        $btnAuto.Text       = L 'btnAuto'
        $btnNoAuto.Text     = L 'btnNoAuto'
        $btnOpenLog.Text    = L 'btnOpenLog'
        $btnOpenNcpa.Text   = L 'btnOpenNcpa'
        $btnAbout.Text      = L 'btnAbout'
        $lblLog.Text        = L 'lblLog'
        $miOpen.Text  = L 'trayOpen'
        $miStart.Text = L 'trayStart'
        $miStop.Text  = L 'trayStop'
        $miExit.Text  = L 'trayExit'
        Update-RoleColumn
        Update-StatusLine
        Update-TrayState
    }

    # ---------------------------------------------------------------- event handlers
    $btnRefresh.Add_Click({
        try { Refresh-Grid } catch { Write-Log ("โหลดรายการการ์ดไม่สำเร็จ: " + $_.Exception.Message) 'ERROR' }
    })

    $btnSetPublic.Add_Click({
        $name = Get-SelectedAdapterName
        if (-not $name) { Show-Info (L 'msgSelectFirst') 'Warning'; return }
        if ($script:SelPrivate.Contains($name)) { $script:SelPrivate.Remove($name) }
        $script:SelPublic = $name
        Update-RoleColumn
        Write-Log ("เลือก '" + $name + "' เป็นต้นทาง (Public) — อินเตอร์เน็ตจะออกจากการ์ดนี้")
    })

    $btnSetPrivate.Add_Click({
        $name = Get-SelectedAdapterName
        if (-not $name) { Show-Info (L 'msgSelectFirst') 'Warning'; return }
        if ($script:SelPublic -eq $name) { Show-Info ((L 'msgCantBoth') -f $name) 'Warning'; return }
        if (-not $script:SelPrivate.Contains($name)) { $script:SelPrivate.Add($name) }
        Update-RoleColumn
        Write-Log ("เลือก '" + $name + "' เป็นปลายทาง (Private) — จะปล่อยอินเตอร์เน็ตผ่านการ์ดนี้")
    })

    $btnClearRole.Add_Click({
        $name = Get-SelectedAdapterName
        if (-not $name) { Show-Info (L 'msgSelectFirst') 'Warning'; return }
        if ($script:SelPublic -eq $name) { $script:SelPublic = $null }
        $script:SelPrivate.Remove($name) | Out-Null
        Update-RoleColumn
        Write-Log ("ล้างบทบาทของ '" + $name + "' แล้ว (ยังไม่ได้เปลี่ยนระบบจริงจนกดเริ่มแชร์)")
    })

    $btnStart.Add_Click({
        try {
            Set-Busy $true
            if (-not $script:SelPublic) { Show-Info (L 'msgNoSource') 'Warning'; return }
            if ($script:SelPrivate.Count -eq 0) { Show-Info (L 'msgNoTarget') 'Warning'; return }

            $rows = Get-AdapterInventory
            $fixedIp = @()
            foreach ($n in $script:SelPrivate) {
                $r = $rows | Where-Object { $_.Name -eq $n } | Select-Object -First 1
                if ($r -and $r.Status -eq 'Up' -and $r.IP -and ($r.IP -notlike '192.168.137.*')) { $fixedIp += ($n + ' (' + $r.IP + ')') }
            }
            if ($fixedIp.Count -gt 0) {
                # เตือนก่อน ICS จะเปลี่ยน IP ตายตัวของผู้ใช้ (คืนค่าได้เมื่อมีข้อมูลสำรองเท่านั้น)
                if (-not (Show-Confirm ((L 'msgStaticTarget') -f ($fixedIp -join ', ')))) {
                    Write-Log 'ผู้ใช้ยกเลิกการเริ่มแชร์ (การ์ดปลายทางมี IP ตายตัว)' 'WARN'
                    return
                }
                Write-Log ("การ์ดปลายทางมี IP ตายตัว: " + ($fixedIp -join ', ') + " — ICS จะเปลี่ยนเป็น 192.168.137.1 และคืนค่าเดิมเมื่อหยุด") 'WARN'
            }

            Write-Log 'กำลังเปิดการแชร์อินเตอร์เน็ต...'
            $backup = Capture-IpBackup -AdapterNames $script:SelPrivate.ToArray()
            $null = Invoke-ApplySharing -PublicAdapter $script:SelPublic -PrivateAdapters $script:SelPrivate.ToArray()

            $cfg = Read-Config
            $auto = if ($cfg) { [bool]$cfg.autoStart } else { $false }
            Save-Config -PublicAdapter $script:SelPublic -PrivateAdapters $script:SelPrivate.ToArray() -AutoStart $auto -IpBackup $backup

            Write-Log 'เปิดการแชร์สำเร็จ ✔'
            Show-Info ((L 'msgStartOk') -f $script:SelPublic, ($script:SelPrivate -join ', ')) 'Information'
        } catch {
            Write-Log ("เกิดข้อผิดพลาด: " + $_.Exception.Message) 'ERROR'
            Show-Info ((L 'applyFailTitle') + "`n" + $_.Exception.Message) 'Error'
        } finally {
            Set-Busy $false
            Refresh-Grid
        }
    })

    $btnStop.Add_Click({
        if (-not (Show-Confirm (L 'msgStopConfirm'))) { return }
        $keepAuto = $false
        try { if (Test-AutoTask) { $keepAuto = -not (Ask-RemoveAutoTask) } } catch { }
        $clean = $null
        try {
            Set-Busy $true
            $clean = Invoke-StopSharingAndRestore
            Write-Log 'หยุดการแชร์ทั้งหมดแล้ว (คืนค่า IP เดิมให้การ์ดปลายทาง)'
        } catch {
            Write-Log ("เกิดข้อผิดพลาด: " + $_.Exception.Message) 'ERROR'
            Show-Info ((L 'stopFailTitle') + "`n" + $_.Exception.Message) 'Error'
        } finally {
            # ปิด autoStart เสมอ แม้ขั้นตอนหยุดแชร์จะ error — ไม่ให้ Scheduled Task เปิดแชร์กลับหลังรีสตาร์ท
            # (ยกเว้นผู้ใช้เลือกเก็บโหมดอัตโนมัติไว้)
            Save-StoppedState -IpBackup $clean -KeepAuto $keepAuto
            Set-Busy $false
            Refresh-Grid
        }
    })

    $btnAuto.Add_Click({
        try {
            Set-Busy $true
            if (-not $script:SelPublic) { Show-Info (L 'msgNoSource') 'Warning'; return }
            if ($script:SelPrivate.Count -eq 0) { Show-Info (L 'msgNoTarget') 'Warning'; return }

            if (-not (Show-Confirm ((L 'msgAutoConfirm') -f $script:SelPublic, ($script:SelPrivate -join ', ')))) { return }

            Write-Log 'กำลังตั้งค่าให้ทำงานอัตโนมัติหลังรีสตาร์ท...'
            $backup = Capture-IpBackup -AdapterNames $script:SelPrivate.ToArray()
            Save-Config -PublicAdapter $script:SelPublic -PrivateAdapters $script:SelPrivate.ToArray() -AutoStart $true -IpBackup $backup
            Register-AutoTask
            Write-Log ("สร้าง Scheduled Task '{0}' แล้ว (โหมด tray + เฝ้าระวัง)" -f $script:TaskName)

            $null = Invoke-ApplySharing -PublicAdapter $script:SelPublic -PrivateAdapters $script:SelPrivate.ToArray()
            Write-Log 'ตั้งค่าอัตโนมัติสำเร็จ ✔ — หลังรีสตาร์ทเครื่อง โปรแกรมจะกลับมาแชร์แบบนี้ให้เอง'
            Show-Info (L 'msgAutoOk') 'Information'
        } catch {
            Write-Log ("เกิดข้อผิดพลาด: " + $_.Exception.Message) 'ERROR'
            Show-Info ((L 'autoFailTitle') + "`n" + $_.Exception.Message) 'Error'
        } finally {
            Set-Busy $false
            Refresh-Grid
        }
    })

    $btnNoAuto.Add_Click({
        try {
            Set-Busy $true
            if (-not (Test-AutoTask)) {
                Show-Info (L 'msgNoAutoNone') 'Information'
                return
            }
            if (-not (Show-Confirm (L 'msgNoAutoConfirm'))) { return }
            Unregister-AutoTask
            $cfg = Read-Config
            if ($cfg) { Save-Config -PublicAdapter $cfg.public -PrivateAdapters $cfg.private -AutoStart $false }
            Write-Log 'ยกเลิกการทำงานอัตโนมัติหลังรีสตาร์ทแล้ว ✔'
            Show-Info (L 'msgNoAutoOk') 'Information'
        } catch {
            Write-Log ("เกิดข้อผิดพลาด: " + $_.Exception.Message) 'ERROR'
            Show-Info ((L 'noAutoFailTitle') + "`n" + $_.Exception.Message) 'Error'
        } finally {
            Set-Busy $false
            Update-StatusLine
        }
    })

    $btnOpenLog.Add_Click({
        try {
            if (-not (Test-Path $script:ApplyLogPath)) { Add-FileLogLine '(log opened)' }
            Start-Process notepad.exe $script:ApplyLogPath
        } catch { Show-Info ((L 'msgOpenFail') -f $_.Exception.Message) 'Error' }
    })

    $btnOpenNcpa.Add_Click({
        try { Start-Process ncpa.cpl } catch { Show-Info ((L 'msgOpenFail') -f $_.Exception.Message) 'Error' }
    })

    $btnAbout.Add_Click({
        Show-Info ((L 'aboutBody') -f $script:Version) 'Information'
    })

    $btnLang.Add_Click({
        $script:Lang = if ($script:Lang -eq 'th') { 'en' } else { 'th' }
        $cfg = Read-Config
        if ($cfg) {
            Save-Config -PublicAdapter $cfg.public -PrivateAdapters $cfg.private -AutoStart ([bool]$cfg.autoStart) -Lang $script:Lang
        } else {
            Save-Config -PublicAdapter '' -PrivateAdapters @() -AutoStart $false -Lang $script:Lang
        }
        Apply-Language
        Refresh-Grid
        Write-Log ("language switched to: " + $script:Lang)
    })

    $miOpen.Add_Click({ Open-MainWindow })

    $miStart.Add_Click({
        try {
            $script:WatcherBusy = $true
            $cfg = Read-Config
            if (-not $cfg -or -not $cfg.public) { Show-Balloon (L 'balloonHideTitle') (L 'msgNoSource'); return }
            $backup = Capture-IpBackup -AdapterNames @($cfg.private)
            $null = Invoke-ApplySharing -PublicAdapter ([string]$cfg.public) -PrivateAdapters @($cfg.private)
            Save-Config -PublicAdapter ([string]$cfg.public) -PrivateAdapters @($cfg.private) -AutoStart ([bool]$cfg.autoStart) -IpBackup $backup
            Show-Balloon (L 'balloonReappliedTitle') (L 'balloonReapplied')
        } catch {
            Show-Balloon (L 'applyFailTitle') $_.Exception.Message
        } finally {
            $script:WatcherBusy = $false
            Update-TrayState
        }
    })

    $miStop.Add_Click({
        # ถามยืนยันเหมือนปุ่มในหน้าจอ (หน้าต่างซ่อนอยู่ จึงเป็นกล่องรายงานที่ไม่มีเจ้าของ)
        if ([System.Windows.Forms.MessageBox]::Show((L 'msgStopConfirm'), 'ยืนยัน', 'YesNo', 'Question') -ne 'Yes') { return }
        $keepAuto = $false
        try { if (Test-AutoTask) { $keepAuto = -not (Ask-RemoveAutoTask -NoOwner) } } catch { }
        $clean = $null
        try {
            $script:WatcherBusy = $true
            $clean = Invoke-StopSharingAndRestore
            Show-Balloon (L 'trayStop') (L 'trayOff')
        } catch {
            Show-Balloon (L 'stopFailTitle') $_.Exception.Message
        } finally {
            Save-StoppedState -IpBackup $clean -KeepAuto $keepAuto
            $script:WatcherBusy = $false
            Update-TrayState
        }
    })

    $miExit.Add_Click({
        $script:ReallyExit = $true
        $script:Form.Close()
    })

    $script:Form.Add_FormClosing({
        param($s, $e)
        if ($script:ReallyExit) { return }
        $e.Cancel = $true
        Hide-To-Tray
        if (-not $script:HideHintShown) {
            $script:HideHintShown = $true
            Show-Balloon (L 'balloonHideTitle') (L 'balloonHide')
        }
    })

    $script:Form.Add_Shown({
        if ($TrayOnly) { Hide-To-Tray }
        else { $script:Form.Activate() }
        try { Refresh-Grid } catch { Write-Log ("โหลดรายการการ์ดไม่สำเร็จ: " + $_.Exception.Message) 'ERROR' }
        Update-TrayState
    })

    Apply-Language
    if (-not $TrayOnly) { Write-Log 'ยินดีต้อนรับ — กดปุ่ม "รีเฟรช / ตรวจอินเตอร์เน็ต" เพื่อเริ่มต้น' }
    else {
        Write-Log 'เริ่มโหมด tray — เฝ้าระวังและกู้คืนการแชร์อัตโนมัติ'
        # บอกครั้งเดียวว่าไอคอนอยู่ที่ไหน (Windows 11 ซ่อนไอคอนใหม่ไว้ในช่องซ่อนไอคอน)
        $hintCfg = Read-Config
        if (-not ($hintCfg -and $hintCfg.trayHint)) {
            Show-Balloon (L 'balloonHintTitle') (L 'balloonHint')
            try {
                if ($hintCfg) { Save-Config -PublicAdapter ([string]$hintCfg.public) -PrivateAdapters @($hintCfg.private) -AutoStart ([bool]$hintCfg.autoStart) -Lang ([string]$hintCfg.lang) -IpBackup $hintCfg.ipBackup -TrayHint $true }
                else { Save-Config -PublicAdapter '' -PrivateAdapters @() -AutoStart $false -TrayHint $true }
            } catch { Write-Log ("บันทึกค่า trayHint ไม่สำเร็จ: " + $_.Exception.Message) 'WARN' }
        }
    }

    [void][System.Windows.Forms.Application]::Run($script:Form)

    try {
        $script:TrayIcon.Visible = $false
        $script:TrayIcon.Dispose()
    } catch { }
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

# โหลดภาษาจาก config
$cfgLang = Read-Config
if ($cfgLang -and ($cfgLang.lang -in 'th', 'en')) { $script:Lang = [string]$cfgLang.lang }

# --- Tray mode และ GUI mode ต้องการสิทธิ์ admin → self-elevate
if (-not (Test-Elevated)) {
    try {
        $elevArgs = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f $script:ScriptPath
        if ($Tray) { $elevArgs = $elevArgs + ' -Tray' }
        Start-Process -FilePath 'powershell.exe' -ArgumentList $elevArgs -Verb RunAs | Out-Null
        exit 0
    } catch {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            [void][System.Windows.Forms.MessageBox]::Show((L 'msgUacCancel'), 'Share My Internet', 'OK', 'Warning')
        } catch { }
        exit 1
    }
}

# --- กันเปิดซ้อน: ถ้ามีตัวหนึ่งรันอยู่แล้ว ให้บอกแล้วจบ (สองตัวจะแย่งกันเปิด/ปิด ICS)
$script:InstanceMutex = Enter-SingleInstance -SignalExisting
if (-not $script:InstanceMutex) {
    if (-not $Tray) {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            [void][System.Windows.Forms.MessageBox]::Show((L 'msgSingleInstance'), 'Share My Internet', 'OK', 'Information')
        } catch { }
    }
    exit 0
}

try {
    if ($Tray) { Show-Gui -TrayOnly }
    else { Show-Gui }
} catch {
    $crashLog = Join-Path $script:ScriptDir 'gui-crash.log'
    $line = "[{0}] FATAL: {1}`n{2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $_.Exception.Message, $_.ScriptStackTrace
    try { Add-Content -Path $crashLog -Value $line -Encoding UTF8 } catch { }
    try {
        Add-Type -AssemblyName System.Windows.Forms
        [void][System.Windows.Forms.MessageBox]::Show(((L 'msgCrash') -f $_.Exception.Message), 'Share My Internet', 'OK', 'Error')
    } catch { }
}
exit 0
