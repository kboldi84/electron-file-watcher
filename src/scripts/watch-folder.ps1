param(
    [string]$Path
)

Write-Output "Watcher script elindult"
Write-Output "Figyelt mappa: $Path"

$watcher = New-Object System.IO.FileSystemWatcher
$watcher.Path = $Path
$watcher.IncludeSubdirectories = $true
$watcher.EnableRaisingEvents = $true
$watcher.NotifyFilter = [IO.NotifyFilters]'FileName, LastWrite, Size'

Register-ObjectEvent $watcher Created | Out-Null
Register-ObjectEvent $watcher Changed | Out-Null

# --- state ---
$lastChanged = @{}
$createdFiles = @{}

function Emit($type, $path)
{
    [PSCustomObject]@{
        Type = $type
        Path = $path
        Time = (Get-Date).ToString("o")
    } | ConvertTo-Json -Compress
}

while ($true)
{
    $event = Wait-Event -Timeout 1
    if ($null -eq $event) { continue }

    $args = $event.SourceEventArgs
    $type = $args.ChangeType.ToString()
    $path = $args.FullPath

    # -------------------------
    # CREATED
    # -------------------------
    if ($type -eq "Created")
    {
        # jelöljük, hogy friss fájl
        $createdFiles[$path] = Get-Date

        Emit $type $path
        Remove-Event -EventIdentifier $event.EventIdentifier
        continue
    }

    # -------------------------
    # CHANGED
    # -------------------------
    if ($type -eq "Changed")
    {
        # ha frissen létrehozott → ignoráljuk a change spamet
        if ($createdFiles.ContainsKey($path))
        {
            $age = (Get-Date) - $createdFiles[$path]

            # 3 másodpercig ignoráljuk a Created utáni Changed-eket
            if ($age.TotalSeconds -lt 3)
            {
                Remove-Event -EventIdentifier $event.EventIdentifier
                continue
            }

            # ha már "megöregedett", kivesszük a created listából
            $createdFiles.Remove($path)
        }

        # debounce ugyanarra a fájlra
        $now = Get-Date

        if ($lastChanged.ContainsKey($path))
        {
            $diff = ($now - $lastChanged[$path]).TotalMilliseconds

            if ($diff -lt 800)
            {
                Remove-Event -EventIdentifier $event.EventIdentifier
                continue
            }
        }

        $lastChanged[$path] = $now

        Emit $type $path
        Remove-Event -EventIdentifier $event.EventIdentifier
        continue
    }

    Remove-Event -EventIdentifier $event.EventIdentifier
}