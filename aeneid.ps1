param(
    [string]$VideoPath
)

$ErrorActionPreference = 'Stop'
$AeneidDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$StartupEntry = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup\Aeneid_resume.bat'
$SaveFile = Join-Path $AeneidDir 'savedata.json'
if (-not $VideoPath) {
    $VideoExtensions = @('.mp4', '.webm', '.ogv')
    $Videos = @(Get-ChildItem -LiteralPath (Join-Path $AeneidDir 'sources') -File -ErrorAction Stop |
        Where-Object { $VideoExtensions -contains $_.Extension.ToLowerInvariant() })
    if ($Videos.Count -ne 1) {
        throw "Expected exactly one supported video in the sources folder; found $($Videos.Count)."
    }
    $VideoPath = $Videos[0].FullName
}
$VideoPath = (Resolve-Path -LiteralPath $VideoPath).Path
$VideoName = Split-Path -Leaf $VideoPath
$TempRoot = Join-Path $env:TEMP ('Aeneid-' + [guid]::NewGuid().ToString('N'))
$TempHtml = Join-Path $TempRoot 'player.html'
$ProfilePath = Join-Path $TempRoot 'edge-profile'
$EdgeCandidates = @()
if (${env:ProgramFiles(x86)}) {
    $EdgeCandidates += Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'
}
if ($env:ProgramFiles) {
    $EdgeCandidates += Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'
}
$EdgeCandidates = $EdgeCandidates | Where-Object { Test-Path -LiteralPath $_ }

if (-not $EdgeCandidates) {
    throw 'Microsoft Edge was not found. Install Edge and run setup.bat again.'
}
$Edge = $EdgeCandidates | Select-Object -First 1

$Progress = [ordered]@{ timestamp = 0; video = $VideoName; completed = $false }
if (Test-Path -LiteralPath $SaveFile) {
    try {
        $Existing = Get-Content -LiteralPath $SaveFile -Raw | ConvertFrom-Json
        if ($Existing.video -eq $VideoName -and -not $Existing.completed) {
            $Progress.timestamp = [Math]::Max(0, [double]$Existing.timestamp)
        }
    } catch {
        # A malformed save starts playback from the beginning.
    }
}

$Listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
$Listener.Start()
$Port = ([System.Net.IPEndPoint]$Listener.LocalEndpoint).Port
$Listener.Stop()
$Http = [System.Net.HttpListener]::new()
$Http.Prefixes.Add("http://127.0.0.1:$Port/")
$Http.Start()

$VideoUriJson = ([uri]$VideoPath).AbsoluteUri | ConvertTo-Json -Compress
$VideoNameJson = $VideoName | ConvertTo-Json -Compress
$TimestampJson = ([double]$Progress.timestamp) | ConvertTo-Json -Compress
$SignalUrlJson = ("http://127.0.0.1:$Port/") | ConvertTo-Json -Compress
$Html = @"
<!doctype html>
<html><head><meta charset="utf-8"><title>Aeneid</title>
<style>
html,body{margin:0;width:100%;height:100%;overflow:hidden;background:#000;color:#fff;font:16px sans-serif}
video{width:100%;height:100%;object-fit:contain}
#message{position:fixed;inset:auto 1rem 1rem;text-align:center;background:#000b;padding:.75rem}
</style></head><body>
<video id="player" controls autoplay></video>
<div id="message">Aeneid is playing. Press Ctrl+Shift+A to stop and remove Aeneid from this PC.</div>
<script>
const video=document.getElementById('player');
const videoUrl=$VideoUriJson, videoName=$VideoNameJson, startAt=$TimestampJson, signalUrl=$SignalUrlJson;
video.src=videoUrl;
video.addEventListener('loadedmetadata',()=>{
  if(Number.isFinite(startAt)&&startAt>0&&startAt<video.duration) video.currentTime=startAt;
  video.play().catch(()=>{document.getElementById('message').textContent='Press Play to begin.';});
},{once:true});
function signal(action){
  const seconds=Number.isFinite(video.currentTime)?video.currentTime:0;
  fetch(signalUrl+action+'?seconds='+encodeURIComponent(seconds)+'&video='+encodeURIComponent(videoName),{mode:'no-cors',cache:'no-store'}).catch(()=>{});
}
setInterval(()=>{if(video.currentTime>0&&!video.ended)signal('progress');},10000);
video.addEventListener('ended',()=>{signal('finish');document.getElementById('message').textContent='Film complete. Aeneid is closing.';setTimeout(()=>window.close(),250);});
document.addEventListener('keydown',event=>{
  if(event.ctrlKey&&event.shiftKey&&event.key.toLowerCase()==='a'){
    event.preventDefault();signal('exit');document.getElementById('message').textContent='Aeneid is closing.';setTimeout(()=>window.close(),250);
  }
});
</script></body></html>
"@

New-Item -ItemType Directory -Force -Path $TempRoot | Out-Null
Set-Content -LiteralPath $TempHtml -Value $Html -Encoding UTF8
$PlayerUri = ([uri]$TempHtml).AbsoluteUri
$Browser = Start-Process -FilePath $Edge -ArgumentList @(
    '--kiosk', $PlayerUri, '--edge-kiosk-type=fullscreen', '--no-first-run',
    ('"--user-data-dir={0}"' -f $ProfilePath)
) -PassThru

try {
    $Done = $false
    while (-not $Done) {
        $Pending = $Http.BeginGetContext($null, $null)
        while (-not $Pending.AsyncWaitHandle.WaitOne(500)) {
            $Browser.Refresh()
            if ($Browser.HasExited) { $Done = $true; break }
        }
        if ($Done) { break }

        $Context = $Http.EndGetContext($Pending)
        $Request = $Context.Request
        $Action = $Request.Url.AbsolutePath.Trim('/').ToLowerInvariant()
        $RequestVideo = $Request.QueryString['video']
        $Seconds = 0.0
        [void][double]::TryParse($Request.QueryString['seconds'], [ref]$Seconds)
        if ($RequestVideo -eq $VideoName) {
            if ($Action -eq 'progress') {
                $Progress.timestamp = [Math]::Max(0, $Seconds)
                $Progress.completed = $false
                $Progress | ConvertTo-Json | Set-Content -LiteralPath $SaveFile -Encoding UTF8
            } elseif ($Action -eq 'finish') {
                $Progress.timestamp = 0
                $Progress.completed = $true
                $Progress | ConvertTo-Json | Set-Content -LiteralPath $SaveFile -Encoding UTF8
                $Done = $true
            } elseif ($Action -eq 'exit') {
                $Done = $true
            }
        }
        $Context.Response.StatusCode = 204
        $Context.Response.Close()
    }
} finally {
    $Http.Stop()
    $Http.Close()

    # Remove only Aeneid's own Startup entry, temporary player, isolated Edge profile, and install.
    Remove-Item -LiteralPath $StartupEntry -Force -ErrorAction SilentlyContinue
    Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -and $_.CommandLine.Contains($ProfilePath) } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Milliseconds 300
    Remove-Item -LiteralPath $TempRoot -Recurse -Force -ErrorAction SilentlyContinue

    # The helper waits for this PowerShell process to exit, then removes the downloaded install folder.
    $Cleanup = Join-Path $env:TEMP ('Aeneid-cleanup-' + [guid]::NewGuid().ToString('N') + '.cmd')
    $CleanupText = "@echo off`r`ntimeout /t 2 /nobreak >nul`r`nrmdir /s /q `"$AeneidDir`"`r`ndel /q `"%~f0`"`r`n"
    Set-Content -LiteralPath $Cleanup -Value $CleanupText -Encoding ASCII
    Start-Process -FilePath $env:ComSpec -ArgumentList @('/c', "`"$Cleanup`"") -WindowStyle Hidden
}
