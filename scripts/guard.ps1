[CmdletBinding()]
param(
    [ValidateSet("Auto", "Allow", "Deny")]
    [string]$TestDecision = "Auto",

    [switch]$ForcePeak,

    [string]$SkillConfigPath = "",

    [ValidateRange(1, 570)]
    [int]$DialogTimeoutSeconds = 300
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$OutputEncoding = [Text.UTF8Encoding]::new($false)

function ConvertTo-AsciiJson {
    param([string]$Json)

    $builder = [Text.StringBuilder]::new($Json.Length)
    foreach ($character in $Json.ToCharArray()) {
        $code = [int]$character
        if ($code -ge 32 -and $code -le 126) {
            [void]$builder.Append($character)
        }
        else {
            [void]$builder.Append(('\u{0:x4}' -f $code))
        }
    }
    $builder.ToString()
}

function Decode-Text {
    param([string]$Base64)
    [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Base64))
}

$noInputReason = Decode-Text "RGVlcFNlZWsg6auY5bOw5pyf5a6I6Zeo5rKh5pyJ5pS25Yiw5Lu75Yqh5L+h5oGv77yM5bey5Li66YG/5YWN6K+v5omj6LS56ICM5YGc5q2i5pys5qyh5Lu75Yqh44CC"
$failureReason = Decode-Text "RGVlcFNlZWsg6auY5bOw5pyf5a6I6Zeo6L+Q6KGM5aSx6LSl77yM5bey5Li66Ziy5q2i6auY5bOw6K6h6LS56ICM5YGc5q2i5pys5qyh5Lu75Yqh44CC6K+m5oOF5bey5YaZ5YWlIGd1YXJkLmxvZ+OAgg=="
$peakMessageTemplate = Decode-Text "5b2T5YmN5aSE5LqOIERlZXBTZWVrIOmrmOWzsOaXtuaute+8iHswfe+8jOWMl+S6rOaXtumXtO+8ie+8jOacrOasoeivt+axguWwmuacquWPkemAge+8jOS5n+ayoeacieS6p+eUn+aooeWei+i0ueeUqOOAguiLpeimgeWPlua2iO+8jOW/veeVpeWNs+WPr++8m+iLpeehruWunuimgeaMiemrmOWzsOS7t+e7p+e7re+8jOivt+aKiuWOn+ivt+axgumHjeaWsOWPkemAge+8jOW5tuWcqOW8gOWktOWKoOS4iuKAnOe7p+e7remrmOWzsO+8muKAneOAgg=="
$approvedContext = Decode-Text "55So5oi35bey5ZyoIERlZXBTZWVrIOmrmOWzsOacn+aYjuehrumAieaLqee7p+e7reOAguivt+S4jeimgeWGjeasoeivoumXruaYr+WQpue7p+e7re+8jOebtOaOpeaJp+ihjOacrOasoeivt+axguOAgg=="
$continuePattern = Decode-Text "XlxzKig/Oue7p+e7remrmOWzsHzlhYHorrjpq5jls7ApXHMqWzrvvJpdP1xzKg=="
$dialogTitle = Decode-Text "RGVlcFNlZWsg6auY5bOw5pyf5o+Q56S6"
$dialogMessageTemplate = Decode-Text "5b2T5YmN5aSE5LqOIERlZXBTZWVrIOmrmOWzsOaXtuaute+8iHswfe+8jOWMl+S6rOaXtumXtO+8ieOAgue7p+e7reacrOasoeS7u+WKoeS8muaMiemrmOWzsOS7t+iuoei0ueOAgg0KDQrmmK/lkKbnu6fnu63mnKzmrKHku7vliqHvvJ8="
$cancelledReason = Decode-Text "5Lu75Yqh5bey5Y+W5raI77yM5rKh5pyJ5Y+R6YCB5qih5Z6L6K+35rGC44CC"
$dialogUnavailableReason = Decode-Text "5peg5rOV5omT5byA6auY5bOw56Gu6K6k56qX5Y+j77yM5bey5oum5oiq5pys5qyh6K+35rGC77yM5pyq5Lqn55Sf5qih5Z6L6LS555So44CC5Y+v6YeN5paw5Y+R6YCB77yM5bm25Zyo5byA5aS05re75Yqg4oCc57un57ut6auY5bOw77ya4oCd5p2l5omL5Yqo56Gu6K6k44CC"
function Test-SkillEnabled {
    param([string]$ConfigPath)

    if (-not (Test-Path -LiteralPath $ConfigPath)) {
        return $true
    }

    $skillPath = [IO.Path]::GetFullPath(
        (Join-Path $PSScriptRoot "..\SKILL.md")
    )
    $inSkillsConfig = $false
    $matchesGuardSkill = $false
    $enabled = $true

    foreach ($line in Get-Content -LiteralPath $ConfigPath) {
        $trimmed = $line.Trim()

        if ($trimmed -eq "[[skills.config]]") {
            $inSkillsConfig = $true
            $matchesGuardSkill = $false
            $enabled = $true
            continue
        }

        if ($trimmed.StartsWith("[[") -and $trimmed -ne "[[skills.config]]") {
            if ($inSkillsConfig -and $matchesGuardSkill) {
                return $enabled
            }

            $inSkillsConfig = $false
            continue
        }

        if (-not $inSkillsConfig) {
            continue
        }

        if ($trimmed -match "^path\s*=\s*(.+)$") {
            $configuredPath = $Matches[1].Trim().Trim([char]39).Trim([char]34)
            try {
                $matchesGuardSkill = (
                    [IO.Path]::GetFullPath($configuredPath) -ieq $skillPath
                )
            }
            catch {
                $matchesGuardSkill = $false
            }
            continue
        }

        if ($trimmed -match "^enabled\s*=\s*(true|false)\s*$") {
            $enabled = $Matches[1] -eq "true"
        }
    }

    if ($inSkillsConfig -and $matchesGuardSkill) {
        return $enabled
    }

    return $true
}

function Stop-DeepSeekPrompt {
    param([string]$Reason)

    $json = @{
        decision = "block"
        reason = $Reason
        systemMessage = $Reason
    } | ConvertTo-Json -Compress

    [Console]::Out.WriteLine((ConvertTo-AsciiJson $json))
    exit 0
}

function Allow-DeepSeekPrompt {
    param([string]$AdditionalContext)

    $json = @{
        hookSpecificOutput = @{
            hookEventName = "UserPromptSubmit"
            additionalContext = $AdditionalContext
        }
    } | ConvertTo-Json -Compress -Depth 4

    [Console]::Out.WriteLine((ConvertTo-AsciiJson $json))
    exit 0
}

function Show-DeepSeekPeakDialog {
    param(
        [string]$Message,
        [int]$TimeoutSeconds
    )

    if (-not ('DeepSeekPeakGuard.DesktopLauncher' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;

namespace DeepSeekPeakGuard {
    public static class DesktopLauncher {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        public struct STARTUPINFO {
            public int cb;
            public string lpReserved;
            public string lpDesktop;
            public string lpTitle;
            public int dwX;
            public int dwY;
            public int dwXSize;
            public int dwYSize;
            public int dwXCountChars;
            public int dwYCountChars;
            public int dwFillAttribute;
            public int dwFlags;
            public short wShowWindow;
            public short cbReserved2;
            public IntPtr lpReserved2;
            public IntPtr hStdInput;
            public IntPtr hStdOutput;
            public IntPtr hStdError;
        }

        [StructLayout(LayoutKind.Sequential)]
        public struct PROCESS_INFORMATION {
            public IntPtr hProcess;
            public IntPtr hThread;
            public int dwProcessId;
            public int dwThreadId;
        }

        [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
        private static extern bool CreateProcess(
            string applicationName,
            StringBuilder commandLine,
            IntPtr processAttributes,
            IntPtr threadAttributes,
            bool inheritHandles,
            uint creationFlags,
            IntPtr environment,
            string currentDirectory,
            ref STARTUPINFO startupInfo,
            out PROCESS_INFORMATION processInformation);

        public static int StartOnDefaultDesktop(string executable, string arguments) {
            var startupInfo = new STARTUPINFO();
            startupInfo.cb = Marshal.SizeOf(startupInfo);
            startupInfo.lpDesktop = @"winsta0\default";

            PROCESS_INFORMATION processInformation;
            var commandLine = new StringBuilder("\"" + executable + "\" " + arguments);

            if (!CreateProcess(
                executable,
                commandLine,
                IntPtr.Zero,
                IntPtr.Zero,
                false,
                0x08000000,
                IntPtr.Zero,
                null,
                ref startupInfo,
                out processInformation)) {
                return -Marshal.GetLastWin32Error();
            }

            return processInformation.dwProcessId;
        }
    }
}
'@
    }

    $requestId = [Guid]::NewGuid().ToString("N")
    $tempRoot = [IO.Path]::GetTempPath()
    $jobPath = Join-Path $tempRoot "deepseek-peak-guard-$requestId.json"
    $resultPath = Join-Path $tempRoot "deepseek-peak-guard-$requestId.result"
    $launcherPid = 0

    try {
        $job = @{
            title = $dialogTitle
            message = $Message
            output = $resultPath
            timeoutMs = $TimeoutSeconds * 1000
        } | ConvertTo-Json -Compress

        [IO.File]::WriteAllText(
            $jobPath,
            $job,
            [Text.UTF8Encoding]::new($false)
        )

        $encodedJobPath = [Convert]::ToBase64String(
            [Text.Encoding]::UTF8.GetBytes($jobPath)
        )
        $childCode = @'
$jobPath = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('__JOB_PATH__'))
$job = Get-Content -LiteralPath $jobPath -Raw -Encoding UTF8 | ConvertFrom-Json

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

namespace DeepSeekPeakGuard {
    public static class DialogNative {
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        public static extern int MessageBoxTimeout(
            IntPtr hWnd,
            string text,
            string caption,
            uint type,
            ushort languageId,
            uint milliseconds);
    }
}
"@

$style = 0x00000004 -bor 0x00000030 -bor 0x00010000 -bor 0x00040000 -bor 0x00000100
$response = [DeepSeekPeakGuard.DialogNative]::MessageBoxTimeout(
    [IntPtr]::Zero,
    [string]$job.message,
    [string]$job.title,
    $style,
    0,
    [uint32]$job.timeoutMs
)

[IO.File]::WriteAllText(
    [string]$job.output,
    [string]$response,
    [Text.UTF8Encoding]::new($false)
)
'@.Replace("__JOB_PATH__", $encodedJobPath)

        $encodedChild = [Convert]::ToBase64String(
            [Text.Encoding]::Unicode.GetBytes($childCode)
        )
        $executable = Join-Path $PSHOME "powershell.exe"
        $arguments = "-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -EncodedCommand $encodedChild"

        $launcherPid = [DeepSeekPeakGuard.DesktopLauncher]::StartOnDefaultDesktop(
            $executable,
            $arguments
        )
        if ($launcherPid -le 0) {
            return "Unavailable"
        }

        $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds + 10)
        while ((Test-Path -LiteralPath $resultPath) -eq $false -and [DateTime]::UtcNow -lt $deadline) {
            Start-Sleep -Milliseconds 200
        }

        if ((Test-Path -LiteralPath $resultPath) -eq $false) {
            try {
                Stop-Process -Id $launcherPid -Force -ErrorAction Stop
            }
            catch {
            }
            return "Unavailable"
        }

        $responseText = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8
        $responseCode = 0
        if (-not [int]::TryParse($responseText.Trim(), [ref]$responseCode)) {
            return "Unavailable"
        }

        if ($responseCode -eq 6) {
            return "Continue"
        }

        return "Cancel"
    }
    finally {
        foreach ($path in @($jobPath, $resultPath, ($resultPath + ".tmp"))) {
            try {
                [IO.File]::Delete($path)
            }
            catch {
            }
        }
    }
}

try {
    $chinaTimeZone = [TimeZoneInfo]::FindSystemTimeZoneById("China Standard Time")
    $now = [TimeZoneInfo]::ConvertTimeFromUtc([DateTime]::UtcNow, $chinaTimeZone)
    $isWeekend = $now.DayOfWeek -in @(
        [DayOfWeek]::Saturday,
        [DayOfWeek]::Sunday
    )

    $isPeak = (-not $isWeekend) -and (
        (($now.TimeOfDay -ge [TimeSpan]::FromHours(9)) -and ($now.TimeOfDay -lt [TimeSpan]::FromHours(12))) -or
        (($now.TimeOfDay -ge [TimeSpan]::FromHours(14)) -and ($now.TimeOfDay -lt [TimeSpan]::FromHours(18)))
    )

    # Statutory holidays are off-peak. Add one YYYY-MM-DD date per line to
    # deepseek-holidays.txt when the official calendar for a new year is out.
    $holidayPath = Join-Path $PSScriptRoot "deepseek-holidays.txt"
    if ($isPeak -and (Test-Path -LiteralPath $holidayPath)) {
        $today = $now.ToString("yyyy-MM-dd")
        $holidayDates = Get-Content -LiteralPath $holidayPath |
            ForEach-Object { $_.Trim() } |
            Where-Object { $_ -and -not $_.StartsWith("#") }

        if ($holidayDates -contains $today) {
            $isPeak = $false
        }
    }

    if ($ForcePeak) {
        $isPeak = $true
    }

    if (-not $isPeak) {
        exit 0
    }
    $codexConfigPath = if ([string]::IsNullOrWhiteSpace($SkillConfigPath)) {
        Join-Path ([Environment]::GetFolderPath("UserProfile")) ".codex\config.toml"
    }
    else {
        $SkillConfigPath
    }

    if (-not (Test-SkillEnabled -ConfigPath $codexConfigPath)) {
        exit 0
    }

    $stdinReader = [IO.StreamReader]::new(
        [Console]::OpenStandardInput(),
        [Text.UTF8Encoding]::new($false),
        $true
    )
    $rawInput = $stdinReader.ReadToEnd()
    $stdinReader.Dispose()
    if ([string]::IsNullOrWhiteSpace($rawInput)) {
        Stop-DeepSeekPrompt $noInputReason
    }

    $payload = $rawInput | ConvertFrom-Json
    $model = [string]$payload.model

    # Leave non-DeepSeek providers untouched if the user switches models.
    if ($model -notmatch "(?i)deepseek") {
        exit 0
    }


    $prompt = [string]$payload.prompt
    if ($prompt -match $continuePattern) {
        Allow-DeepSeekPrompt $approvedContext
    }

    $window = if ($now.Hour -lt 12) { "09:00-12:00" } else { "14:00-18:00" }
    if ($TestDecision -eq "Allow") {
        exit 0
    }

    if ($TestDecision -eq "Deny") {
        Stop-DeepSeekPrompt $cancelledReason
    }

    try {
        $choice = Show-DeepSeekPeakDialog `
            -Message ($dialogMessageTemplate -f $window) `
            -TimeoutSeconds $DialogTimeoutSeconds
    }
    catch {
        try {
            $dialogLogPath = Join-Path ([IO.Path]::GetTempPath()) "deepseek-peak-guard.log"
            $dialogLogLine = "{0:o} Dialog launch failed: {1}: {2} | {3}" -f [DateTime]::UtcNow, $_.Exception.GetType().FullName, $_.Exception.Message, $_.ScriptStackTrace
            Add-Content -LiteralPath $dialogLogPath -Value $dialogLogLine -Encoding UTF8
        }
        catch {
        }
        $choice = "Unavailable"
    }

    if ($choice -eq "Continue") {
        Allow-DeepSeekPrompt $approvedContext
    }

    if ($choice -eq "Cancel") {
        Stop-DeepSeekPrompt $cancelledReason
    }

    Stop-DeepSeekPrompt $dialogUnavailableReason
}
catch {
    # Fail closed: a broken guard must not silently spend at peak prices.
    try {
        $logPath = Join-Path ([IO.Path]::GetTempPath()) "deepseek-peak-guard.log"
        $logLine = "{0:o} {1}: {2}" -f [DateTime]::UtcNow, $_.Exception.GetType().FullName, $_.Exception.Message
        Add-Content -LiteralPath $logPath -Value $logLine -Encoding UTF8
    }
    catch {
    }

    Stop-DeepSeekPrompt $failureReason
}
