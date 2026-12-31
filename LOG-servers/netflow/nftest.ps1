param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$ServerIP,

    [int]$Port = 2055
)

Write-Host ""
Write-Host "==================================" -ForegroundColor Cyan
Write-Host "       NETFLOW UDP TEST" -ForegroundColor Cyan
Write-Host "==================================" -ForegroundColor Cyan

# UDP kliens létrehozása
$UdpClient = New-Object System.Net.Sockets.UdpClient

try {
    $Message = "TEST-NETFLOW-FROM-WINDOWS"
    $Bytes = [System.Text.Encoding]::ASCII.GetBytes($Message)

    # Csomag küldése
    $Sent = $UdpClient.Send(
        $Bytes,
        $Bytes.Length,
        $ServerIP,
        $Port
    )

    Write-Host "[OK] UDP csomag elkuldve!" -ForegroundColor Green
    Write-Host "Cel szerver : $ServerIP"
    Write-Host "Cel port    : $Port/UDP"
    Write-Host "Meret       : $Sent byte"
    Write-Host "Adat        : $Message"
}
catch {
    Write-Host "[ERROR] Kuldesi hiba!" -ForegroundColor Red
    Write-Host $_.Exception.Message
}
finally {
    $UdpClient.Close()
}

Write-Host ""
Write-Host "A csomag elkuldese befejezodott."
Write-Host "Figyelem: ez UDP tesztcsomag, nem valodi NetFlow rekord."
