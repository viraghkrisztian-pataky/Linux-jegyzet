<#
.SYNOPSIS
    Tobb veletlenszeru MAC-cim generalasa es a teljes DHCP DORA folyamat (Discover, Offer, Request, Ack) vegigvitele es naplozasa.
.EXAMPLE
    .\DHCP_DORA.ps1 -InterfaceAlias "Ethernet 3"
.EXAMPLE
    .\DHCP_DORA.ps1 -InterfaceIndex 5 -Count 5 -ReleaseAfter
#>

[CmdletBinding(DefaultParameterSetName = 'ByAlias')]
param (
    [Parameter(Mandatory = $true, ParameterSetName = 'ByAlias', Position = 0)]
    [string]$InterfaceAlias,

    [Parameter(Mandatory = $true, ParameterSetName = 'ByIndex')]
    [int]$InterfaceIndex,

    [Parameter()]
    [ValidateRange(1, 254)]
    [int]$Count = 5,

    [Parameter()]
    [switch]$NoBroadcastFlag,

    [Parameter()]
    [switch]$ReleaseAfter,

    [Parameter()]
    [ValidateRange(1, 60)]
    [int]$Timeout = 5
)

# Segedfuggveny DHCP csomag osszeallitasahoz
function New-DhcpPacketBytes {
    param (
        [byte]$MessageType,     # 1=Discover, 3=Request, 7=Release
        [byte[]]$MacBytes,
        [byte[]]$Xid,
        [bool]$Broadcast,
        [System.Net.IPAddress]$ClientIP = [System.Net.IPAddress]::Any,
        [System.Net.IPAddress]$RequestedIP = $null,
        [System.Net.IPAddress]$ServerIP = $null
    )

    $Pkt = New-Object byte[] 300
    $Pkt[0] = 0x01 # OP: BOOTREQUEST
    $Pkt[1] = 0x01 # HTYPE: Ethernet
    $Pkt[2] = 0x06 # HLEN: 6 bajt
    $Pkt[3] = 0x00 # HOPS: 0

    [Array]::Copy($Xid, 0, $Pkt, 4, 4)

    if ($Broadcast -and $MessageType -ne 7) {
        $Pkt[10] = 0x80
        $Pkt[11] = 0x00
    }

    # CIADDR (12..15 bajt - Release eseten kitoltendo)
    if ($ClientIP -ne [System.Net.IPAddress]::Any) {
        [Array]::Copy($ClientIP.GetAddressBytes(), 0, $Pkt, 12, 4)
    }

    # CHADDR (28..33 bajt)
    [Array]::Copy($MacBytes, 0, $Pkt, 28, 6)

    # Magic Cookie (236..239 bajt)
    [Array]::Copy([byte[]](0x63, 0x82, 0x53, 0x63), 0, $Pkt, 236, 4)

    # DHCP Opciok (240. bajttol)
    $Off = 240
    # Option 53: DHCP Message Type
    $Pkt[$Off++] = 53; $Pkt[$Off++] = 1; $Pkt[$Off++] = $MessageType

    # Option 50: Requested IP Address (Request eseten)
    if ($null -ne $RequestedIP) {
        $Pkt[$Off++] = 50; $Pkt[$Off++] = 4
        [Array]::Copy($RequestedIP.GetAddressBytes(), 0, $Pkt, $Off, 4)
        $Off += 4
    }

    # Option 54: DHCP Server Identifier (Request / Release eseten)
    if ($null -ne $ServerIP) {
        $Pkt[$Off++] = 54; $Pkt[$Off++] = 4
        [Array]::Copy($ServerIP.GetAddressBytes(), 0, $Pkt, $Off, 4)
        $Off += 4
    }

    # Option 55: Parameter Request List (Discover / Request eseten)
    if ($MessageType -in @(1, 3)) {
        $Pkt[$Off++] = 55; $Pkt[$Off++] = 5
        $Pkt[$Off++] = 1; $Pkt[$Off++] = 3; $Pkt[$Off++] = 6; $Pkt[$Off++] = 15; $Pkt[$Off++] = 51
    }

    # Option 255: End
    $Pkt[$Off++] = 255
    return ,$Pkt
}

# Segedfuggveny DHCP valasz fogadasahoz es ertelmezesehez
function Receive-DhcpReply {
    param (
        [System.Net.Sockets.UdpClient]$Client,
        [byte[]]$ExpectedXid,
        [int]$TimeoutSec
    )

    $RemoteEP = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Any, 0)
    $Sw = [System.Diagnostics.Stopwatch]::StartNew()

    while ($Sw.Elapsed.TotalSeconds -lt $TimeoutSec) {
        try {
            $Resp = $Client.Receive([ref]$RemoteEP)
            if ($Resp.Length -ge 240) {
                $RespXid = $Resp[4..7]
                if (($ExpectedXid -join ',') -ne ($RespXid -join ',')) { continue }

                $YIAddr = [System.Net.IPAddress]::new($Resp[16..19])
                $Opts = @{}
                $Idx = 240

                while ($Idx -lt $Resp.Length -and $Resp[$Idx] -ne 255) {
                    $Code = $Resp[$Idx++]
                    if ($Code -eq 0) { continue }
                    $Len = $Resp[$Idx++]
                    $Bytes = $Resp[$Idx..($Idx + $Len - 1)]
                    $Idx += $Len

                    switch ($Code) {
                        1  { $Opts['SubnetMask'] = ([System.Net.IPAddress]::new($Bytes)).ToString() }
                        3  { $Opts['Router']     = ([System.Net.IPAddress]::new($Bytes[0..3])).ToString() }
                        6  {
                            $DnsArr = for ($i = 0; $i -lt $Bytes.Length; $i += 4) {
                                ([System.Net.IPAddress]::new($Bytes[$i..($i+3)])).ToString()
                            }
                            $Opts['DNS'] = $DnsArr -join ', '
                        }
                        51 {
                            if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($Bytes) }
                            $Opts['LeaseTimeSec'] = [BitConverter]::ToUInt32($Bytes, 0)
                        }
                        53 {
                            $Opts['MessageTypeCode'] = $Bytes[0]
                            $Opts['MessageType'] = switch ($Bytes[0]) {
                                2 { 'DHCPOFFER' }
                                5 { 'DHCPACK' }
                                6 { 'DHCPNAK' }
                                default { "Type($($Bytes[0]))" }
                            }
                        }
                        54 { $Opts['ServerIP'] = [System.Net.IPAddress]::new($Bytes) }
                    }
                }

                return [PSCustomObject]@{
                    YIAddr          = $YIAddr
                    MessageTypeCode = $Opts['MessageTypeCode']
                    MessageType     = $Opts['MessageType']
                    ServerIP        = $Opts['ServerIP']
                    SubnetMask      = $Opts['SubnetMask']
                    Router          = $Opts['Router']
                    DNS             = $Opts['DNS']
                    LeaseTimeSec    = $Opts['LeaseTimeSec']
                }
            }
        }
        catch [System.Net.Sockets.SocketException] {
            if ($_.Exception.SocketErrorCode -eq [System.Net.Sockets.SocketError]::TimedOut) {
                return $null
            }
            throw
        }
    }
    return $null
}

# 1. Interfesz es IP-cim feloldasa
try {
    if ($PSCmdlet.ParameterSetName -eq 'ByAlias') {
        $NetAdapter = Get-NetAdapter -Name $InterfaceAlias -ErrorAction Stop
    }
    else {
        $NetAdapter = Get-NetAdapter -InterfaceIndex $InterfaceIndex -ErrorAction Stop
    }

    if ($NetAdapter.Status -ne 'Up') {
        Write-Warning "A kivalasztott interfesz ($($NetAdapter.Name)) allapota: $($NetAdapter.Status). Lehet, hogy a kuldes sikertelen lesz."
    }

    $IPConfig = Get-NetIPAddress -InterfaceIndex $NetAdapter.ifIndex -AddressFamily IPv4 -ErrorAction Stop | Select-Object -First 1
    $LocalIP = [System.Net.IPAddress]::Parse($IPConfig.IPAddress)
}
catch {
    Write-Error "Nem sikerult lekerni az interfesz vagy az IPv4 cim adatait: $_"
    return
}

# 2. UDP Socketek inicializalasa
$SendClient = $null
$RecvClient = $null
$Results = @()
$Rand = New-Object System.Random
$UseBroadcast = -not $NoBroadcastFlag

try {
    $LocalEndPoint = New-Object System.Net.IPEndPoint($LocalIP, 0)
    $RecvEndPoint = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Any, 68)
    $BroadcastEndPoint = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Broadcast, 67)

    $SendClient = New-Object System.Net.Sockets.UdpClient
    $SendClient.EnableBroadcast = $true
    $SendClient.Client.Bind($LocalEndPoint)

    $RecvClient = New-Object System.Net.Sockets.UdpClient
    $RecvClient.EnableBroadcast = $true
    $RecvClient.ExclusiveAddressUse = $false
    $RecvClient.Client.SetSocketOption([System.Net.Sockets.SocketOptionLevel]::Socket, [System.Net.Sockets.SocketOptionName]::ReuseAddress, $true)
    $RecvClient.Client.ReceiveTimeout = $Timeout * 1000
    $RecvClient.Client.Bind($RecvEndPoint)

    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "DHCP DORA teszt inditasa ($Count db generalt MAC-cimmel)" -ForegroundColor Cyan
    Write-Host "  Interfesz     : $($NetAdapter.Name) (Index: $($NetAdapter.ifIndex))"
    Write-Host "  Helyi IP      : $LocalIP"
    Write-Host "  BroadcastFlag : $(if ($UseBroadcast) { 'ON' } else { 'OFF' })"
    Write-Host "  Release utana : $(if ($ReleaseAfter) { 'IGEN' } else { 'NEM' })"
    Write-Host "============================================================`n" -ForegroundColor Cyan

    for ($n = 1; $n -le $Count; $n++) {
        # MAC-cim es XID generalasa
        $MacBytes = New-Object byte[] 6
        $Rand.NextBytes($MacBytes)
        $MacBytes[0] = ($MacBytes[0] -band 0xFE) -bor 0x02
        $FormattedMac = ($MacBytes | ForEach-Object { $_.ToString('X2') }) -join ':'

        $Xid = New-Object byte[] 4
        $Rand.NextBytes($Xid)
        $XidHex = ($Xid | ForEach-Object { $_.ToString('X2') }) -join ''

        Write-Host "[$n/$Count] Kliens MAC: $FormattedMac (XID: 0x$XidHex)" -ForegroundColor White

        # --- 1. LEPES: DISCOVER ---
        Write-Host "  [D] DISCOVER kuldese (255.255.255.255:67)..."
        $DiscoverPkt = New-DhcpPacketBytes -MessageType 1 -MacBytes $MacBytes -Xid $Xid -Broadcast $UseBroadcast
        [void]$SendClient.Send($DiscoverPkt, $DiscoverPkt.Length, $BroadcastEndPoint)

        # --- 2. LEPES: OFFER ---
        $Offer = Receive-DhcpReply -Client $RecvClient -ExpectedXid $Xid -TimeoutSec $Timeout
        if ($null -eq $Offer -or $Offer.MessageTypeCode -ne 2) {
            Write-Host "  [O] OFFER: TIMEOUT (nem erkezett ajanlat)`n" -ForegroundColor Yellow
            $Results += [PSCustomObject]@{
                '#'          = $n
                ClientMAC    = $FormattedMac
                DORA_Status  = 'TIMEOUT (Offer)'
                AssignedIP   = '-'
                ServerIP     = '-'
                SubnetMask   = '-'
                Gateway      = '-'
                DNS          = '-'
                LeaseTimeSec = '-'
            }
            continue
        }

        $OfferedIP = $Offer.YIAddr
        $DhcpServerIP = if ($Offer.ServerIP) { $Offer.ServerIP } else { [System.Net.IPAddress]::Broadcast }
        Write-Host "  [O] OFFER fogadva -> Felajanlott IP: $OfferedIP | Szerver: $DhcpServerIP" -ForegroundColor Green

        # --- 3. LEPES: REQUEST ---
        Write-Host "  [R] REQUEST kuldese -> IP igenylese ($OfferedIP) a szervertol ($DhcpServerIP)..."
        $RequestPkt = New-DhcpPacketBytes -MessageType 3 -MacBytes $MacBytes -Xid $Xid -Broadcast $UseBroadcast -RequestedIP $OfferedIP -ServerIP $DhcpServerIP
        [void]$SendClient.Send($RequestPkt, $RequestPkt.Length, $BroadcastEndPoint)

        # --- 4. LEPES: ACKNOWLEDGE (ACK / NAK) ---
        $Ack = Receive-DhcpReply -Client $RecvClient -ExpectedXid $Xid -TimeoutSec $Timeout
        if ($null -eq $Ack) {
            Write-Host "  [A] ACK: TIMEOUT (nem erkezett visszaigazolas)`n" -ForegroundColor Yellow
            $Results += [PSCustomObject]@{
                '#'          = $n
                ClientMAC    = $FormattedMac
                DORA_Status  = 'TIMEOUT (Ack)'
                AssignedIP   = $OfferedIP.ToString()
                ServerIP     = $DhcpServerIP.ToString()
                SubnetMask   = '-'
                Gateway      = '-'
                DNS          = '-'
                LeaseTimeSec = '-'
            }
            continue
        }

        if ($Ack.MessageTypeCode -eq 5) {
            Write-Host "  [A] DHCPACK fogadva -> Sikeres cimosztas: $($Ack.YIAddr) (Lease: $($Ack.LeaseTimeSec) mp)" -ForegroundColor Green
            $StatusText = 'DORA OK (ACK)'
        }
        else {
            Write-Host "  [A] $($Ack.MessageType) fogadva -> A szerver elutasitotta a kerest!" -ForegroundColor Red
            $StatusText = "FAILED ($($Ack.MessageType))"
        }

        # Opcionalis RELEASE lepes
        if ($ReleaseAfter -and $Ack.MessageTypeCode -eq 5) {
            Write-Host "  [-] RELEASE kuldese -> $($Ack.YIAddr) felszabaditasa..." -ForegroundColor DarkGray
            $ReleasePkt = New-DhcpPacketBytes -MessageType 7 -MacBytes $MacBytes -Xid $Xid -Broadcast $false -ClientIP $Ack.YIAddr -ServerIP $DhcpServerIP
            $ServerEP = New-Object System.Net.IPEndPoint($DhcpServerIP, 67)
            [void]$SendClient.Send($ReleasePkt, $ReleasePkt.Length, $ServerEP)
            $StatusText += ' + Released'
        }

        Write-Host ""
        $Results += [PSCustomObject]@{
            '#'          = $n
            ClientMAC    = $FormattedMac
            DORA_Status  = $StatusText
            AssignedIP   = $Ack.YIAddr.ToString()
            ServerIP     = $DhcpServerIP.ToString()
            SubnetMask   = $Ack.SubnetMask
            Gateway      = $Ack.Router
            DNS          = $Ack.DNS
            LeaseTimeSec = $Ack.LeaseTimeSec
        }

        if ($n -lt $Count) { Start-Sleep -Milliseconds 300 }
    }

    Write-Host "Osszesitett DORA eredmenyek:" -ForegroundColor Cyan
    $Results | Format-Table -AutoSize
}
finally {
    if ($SendClient) { $SendClient.Close(); $SendClient.Dispose() }
    if ($RecvClient) { $RecvClient.Close(); $RecvClient.Dispose() }
}
