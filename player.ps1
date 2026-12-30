$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$managerType = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager,Windows.Media.Control,ContentType=WindowsRuntime]
$propsType = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties,Windows.Media.Control,ContentType=WindowsRuntime]
$streamType = [Windows.Storage.Streams.IRandomAccessStreamWithContentType,Windows.Storage.Streams,ContentType=WindowsRuntime]
$asyncMethod = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.IsGenericMethodDefinition -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
} | Select-Object -First 1
function Wait-Result($operation, $type) {
    $task = $asyncMethod.MakeGenericMethod($type).Invoke($null,@($operation))
    if (!$task.Wait(3500)) {throw 'Media timeout'}
    return $task.Result
}
function Read-Cover($thumb) {
    if (!$thumb) {return ''}
    $raw = Wait-Result ($thumb.OpenReadAsync()) $streamType
    try {
        if ($raw.Size -gt 5242880) {return ''}
        $stream = [System.IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($raw)
        $mem = New-Object System.IO.MemoryStream
        $stream.CopyTo($mem)
        $mime = $raw.ContentType
        if ($mime -notmatch '^image/(png|jpeg|jpg|webp|bmp)$') {$mime='image/jpeg'}
        return "data:$mime;base64," + [Convert]::ToBase64String($mem.ToArray())
    } finally {if ($stream) {$stream.Dispose()} else {$raw.Dispose()}}
}
function Publish-State($data) {
    $json = ConvertTo-Json -InputObject $data -Compress
    [Console]::Out.WriteLine([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json)))
    [Console]::Out.Flush()
}
$manager = Wait-Result ($managerType::RequestAsync()) $managerType
[Console]::Error.WriteLine('Waiting for Yandex Music Mod...')
$key=''; $lastMessage=''; $selected='ru.yandex.desktop.music.mod'
while ($true) {
    try {
        $sessions = @($manager.GetSessions())
        $session = $sessions | Where-Object {
            if ($selected) {$_.SourceAppUserModelId -eq $selected}
            else {$_.SourceAppUserModelId -match '(yandex|яндекс|^ya[. _-]).*(music|музык)|(music|музык).*yandex'}
        } | Sort-Object { $_.GetPlaybackInfo().PlaybackStatus.ToString() -eq 'Playing' } -Descending | Select-Object -First 1
        if (!$session) {
            if ($key) {Publish-State $null; $key=''}
            $msg = 'Ожидание. Доступные источники: ' + ($sessions.SourceAppUserModelId -join ', ')
            if ($msg -ne $lastMessage) {[Console]::Error.WriteLine('Waiting for playback...'); $lastMessage=$msg}
            Start-Sleep -Milliseconds 900
            continue
        }
        $props = Wait-Result ($session.TryGetMediaPropertiesAsync()) $propsType
        $status = $session.GetPlaybackInfo().PlaybackStatus.ToString()
        $line = $session.GetTimelineProperties()
        $now = [DateTimeOffset]::UtcNow
        $playing = $status -eq 'Playing'
        $title = $props.Title
        if ($status -notin @('Playing','Paused')) {$title=''}
        $id = "$title|$($props.Artist)|$($props.AlbumTitle)"
        if ($id -ne $key) {
            $key=$id; $cover=''; $retry=0; $fallback=0; $previous=$now
            $lastMessage=$id; [Console]::Error.WriteLine("$($props.Artist) - $title")
        }
        if (!$cover -and $retry -le $now.ToUnixTimeSeconds()) {
            try {$cover = Read-Cover $props.Thumbnail} catch {$cover=''}
            $retry=$now.ToUnixTimeSeconds()+4
        }
        $duration = [Math]::Max(0.0,($line.EndTime - $line.StartTime).TotalSeconds)
        if ($playing) {$fallback+=($now-$previous).TotalSeconds}
        $previous=$now
        $position=$fallback
        if ($duration -gt 0) {
            $position=($line.Position-$line.StartTime).TotalSeconds
            $elapsed=($now - $line.LastUpdatedTime).TotalSeconds
            if ($playing -and $elapsed -gt 0 -and $elapsed -lt $duration) {$position+=$elapsed}
            $fallback=$position
        }
        $sendCover=$cover
        if ($cover -and $sentCover -eq $cover -and $now.ToUnixTimeSeconds() -lt $refresh) {$sendCover=$null}
        else {$sentCover=$cover; $refresh=$now.ToUnixTimeSeconds()+60}
        Publish-State @{title=$title;artist=$props.Artist;cover=$sendCover;playing=$playing;position=$position;duration=$duration;at=$now.ToUnixTimeMilliseconds()}
    } catch {[Console]::Error.WriteLine($_.Exception.Message); Start-Sleep -Seconds 1}
    Start-Sleep -Milliseconds 800
}
