# --- CONFIG ---
$steamCmdPath = "C:\steamcmd\steamcmd.exe"
$installDir   = "C:\steamcmd\steamapps\common\EnshroudedServer"
$serverExe    = "$installDir\enshrouded_server.exe"
$appId = 2278520 # Replace with Steam Game ID
$discordWebhook = "https://discord.com/api/webhooks/replace_me" # Replace with your own Discord Webhook ID URL
$restartDelaySeconds = 15
$checkIntervalSeconds = 3600  # Steam update check interval

# --- DISCORD FUNCTION ---
function Send-Discord($message) {
    $utf8NoBOM = New-Object System.Text.UTF8Encoding($False)
    $json = "{ `"content`": `"$message`" }"
    $bytes = $utf8NoBOM.GetBytes($json)

    $req = [System.Net.HttpWebRequest]::Create($discordWebhook)
    $req.Method = "POST"
    $req.ContentType = "application/json"
    $req.ContentLength = $bytes.Length

    $stream = $req.GetRequestStream()
    $stream.Write($bytes, 0, $bytes.Length)
    $stream.Close()

    $resp = $req.GetResponse()
    $resp.Close()
}

# --- STEAMCMD AUTO-UPDATE ---
function Update-Server {
    Write-Host "Running SteamCMD update..."
    $output = & $steamCmdPath +login anonymous +app_update $appId +quit 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "SteamCMD failed!"
        Send-Discord "SteamCMD update failed!"
        return $false
    }

    # Detect if an update occurred
    if ($output -match "already up to date") {
        Write-Host "No update available."
        return $false
    } else {
        Write-Host "Update installed."
        Send-Discord "Enshrouded update installed. Restarting server."
        return $true
    }
}

# --- START SERVER ---
function Start-Server {
    Write-Host "Starting Enshrouded server..."
    Send-Discord "Enshrouded server starting."
    $proc = Start-Process -FilePath $serverExe -PassThru
    return $proc
}

# --- STOP SERVER ---
function Stop-Server($proc) {
    if ($proc -is [System.Diagnostics.Process]) {
        Write-Host "Stopping server..."
        Stop-Process -Id $proc.Id -Force
        $proc.WaitForExit()
        Write-Host "Server stopped."
    } else {
        Write-Host "Warning: invalid process object, cannot stop server."
    }
}

# --- INITIAL UPDATE + START ---
Write-Host "=== Enshrouded Watchdog Started ==="
Update-Server
$server = Start-Server
$lastUpdateCheck = Get-Date

# --- WATCHDOG LOOP ---
while ($true) {
    Start-Sleep -Seconds 5  # short interval for quick crash/manual-close detection

    # --- Detect crash or manual close ---
    if ($server.HasExited) {
        Write-Host "Server closed or crashed. Restarting..."
        Send-Discord "Enshrouded server closed or crashed. Restarting."
        Start-Sleep -Seconds $restartDelaySeconds
        $server = Start-Server
        $lastUpdateCheck = Get-Date
        continue
    }

    # --- Periodic Steam update check ---
    if ((Get-Date) -gt $lastUpdateCheck.AddSeconds($checkIntervalSeconds)) {
        if (Update-Server) {
            Stop-Server $server
            Start-Sleep -Seconds $restartDelaySeconds
            $server = Start-Server
        }
        $lastUpdateCheck = Get-Date
    }
}
