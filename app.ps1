[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Web.Extensions

$script:ApiUrl = "https://discord.com/api/v9/applications/detectable"
$script:CacheFile = Join-Path $PSScriptRoot "games_cache.tsv"
$script:TempDir = Join-Path $PSScriptRoot ".temp_games"
$script:DummyBin = Join-Path $PSScriptRoot ".dummy_host.exe"
$script:FallbackExe = "$env:SystemRoot\System32\ping.exe"
$script:UseCustomDummy = $false

$script:AllGames = @()
$script:Queue = @()
$script:CurrentIndex = 0
$script:RemainingSec = 0
$script:CurrentProc = $null
$script:Running = $false
$script:Langs = @("TR", "EN", "DE", "RO", "ES", "FR", "RU", "PT")
$script:LangIdx = 0
$script:Lang = "TR"

$script:I18n = @{
    TR = @{ Search="Oyun ara..."; Random="Rastgele 100"; Clear="Temizle"; Dur="sn"; Start="Baslat"; Stop="Durdur"; Loading="Liste cekiliyor..."; Ready="{0} oyun hazir"; Selected="{0} secili"; Playing="[{0}/{1}] {2}  -  {3}s"; Done="Tamamlandi"; Stopped="Durduruldu"; NoSel="En az 1 oyun sec." }
    EN = @{ Search="Search games..."; Random="Random 100"; Clear="Clear"; Dur="sec"; Start="Start"; Stop="Stop"; Loading="Fetching list..."; Ready="{0} games ready"; Selected="{0} selected"; Playing="[{0}/{1}] {2}  -  {3}s"; Done="Completed"; Stopped="Stopped"; NoSel="Select at least 1 game." }
    DE = @{ Search="Spiel suchen..."; Random="Zufall 100"; Clear="Leeren"; Dur="sek"; Start="Starten"; Stop="Stoppen"; Loading="Lade Liste..."; Ready="{0} Spiele bereit"; Selected="{0} gewaehlt"; Playing="[{0}/{1}] {2}  -  {3}s"; Done="Fertig"; Stopped="Gestoppt"; NoSel="Mindestens 1 Spiel waehlen." }
    RO = @{ Search="Cauta jocuri..."; Random="Random 100"; Clear="Sterge"; Dur="sec"; Start="Start"; Stop="Stop"; Loading="Se incarca..."; Ready="{0} jocuri gata"; Selected="{0} selectate"; Playing="[{0}/{1}] {2}  -  {3}s"; Done="Finalizat"; Stopped="Oprit"; NoSel="Selecteaza cel putin 1 joc." }
    ES = @{ Search="Buscar juegos..."; Random="Azar 100"; Clear="Limpiar"; Dur="seg"; Start="Iniciar"; Stop="Detener"; Loading="Cargando..."; Ready="{0} juegos listos"; Selected="{0} elegidos"; Playing="[{0}/{1}] {2}  -  {3}s"; Done="Completado"; Stopped="Detenido"; NoSel="Selecciona al menos 1 juego." }
    FR = @{ Search="Rechercher..."; Random="Aleatoire 100"; Clear="Effacer"; Dur="sec"; Start="Demarrer"; Stop="Arreter"; Loading="Chargement..."; Ready="{0} jeux prets"; Selected="{0} choisis"; Playing="[{0}/{1}] {2}  -  {3}s"; Done="Termine"; Stopped="Arrete"; NoSel="Choisis au moins 1 jeu." }
    RU = @{ Search="Poisk igr..."; Random="Sluchaynye 100"; Clear="Ochistit"; Dur="sek"; Start="Start"; Stop="Stop"; Loading="Zagruzka..."; Ready="{0} igr gotovo"; Selected="{0} vybrano"; Playing="[{0}/{1}] {2}  -  {3}s"; Done="Gotovo"; Stopped="Ostanovleno"; NoSel="Vyberi hotya by 1 igru." }
    PT = @{ Search="Buscar jogos..."; Random="Aleatorio 100"; Clear="Limpar"; Dur="seg"; Start="Iniciar"; Stop="Parar"; Loading="Carregando..."; Ready="{0} jogos prontos"; Selected="{0} selecionados"; Playing="[{0}/{1}] {2}  -  {3}s"; Done="Concluido"; Stopped="Parado"; NoSel="Selecione pelo menos 1 jogo." }
}

function T($k) { return $script:I18n[$script:Lang][$k] }

function Ensure-DummyExe {
    if (Test-Path $script:DummyBin) { $script:UseCustomDummy = $true; return }
    try {
        $cs = @"
using System;
using System.Windows.Forms;
public class Host {
    [STAThread]
    public static void Main() {
        var f = new Form { Text = "Game", Width = 120, Height = 60, WindowState = FormWindowState.Minimized };
        Application.Run(f);
    }
}
"@
        Add-Type -TypeDefinition $cs -OutputAssembly $script:DummyBin -OutputType WindowsApplication -ReferencedAssemblies "System.Windows.Forms" -ErrorAction Stop
        $script:UseCustomDummy = $true
    } catch { $script:UseCustomDummy = $false }
}

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Spoofcord" Width="640" Height="580"
        WindowStartupLocation="CenterScreen" WindowStyle="None"
        AllowsTransparency="True" Background="Transparent" ResizeMode="NoResize"
        FontFamily="Segoe UI">
    <Window.Resources>
        <Style x:Key="GhostBtn" TargetType="Button">
            <Setter Property="Background" Value="#16171C"/>
            <Setter Property="Foreground" Value="#D1D5DB"/>
            <Setter Property="BorderBrush" Value="#252730"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="FontWeight" Value="Medium"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#1F2129"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#343846"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Opacity" Value="0.35"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="PrimaryBtn" TargetType="Button">
            <Setter Property="Background" Value="#EDEDEF"/>
            <Setter Property="Foreground" Value="#0C0D10"/>
            <Setter Property="FontSize" Value="12.5"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="6" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Opacity" Value="0.9"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Opacity" Value="0.3"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="IconBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Width" Value="28"/>
            <Setter Property="Height" Value="26"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="5">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#1E2028"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Border Background="#0E0F12" BorderBrush="#22242C" BorderThickness="1" CornerRadius="10">
        <Grid>
            <Grid.RowDefinitions>
                <RowDefinition Height="42"/>
                <RowDefinition Height="1"/>
                <RowDefinition Height="*"/>
                <RowDefinition Height="1"/>
                <RowDefinition Height="56"/>
            </Grid.RowDefinitions>

            <Grid x:Name="TitleBar" Grid.Row="0" Background="Transparent" Margin="16,0,10,0">
                <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                    <Ellipse Width="8" Height="8" Fill="#5865F2" Margin="0,1,8,0"/>
                    <TextBlock Text="Spoofcord" Foreground="#E4E6EB" FontSize="13" FontWeight="SemiBold" VerticalAlignment="Center"/>
                </StackPanel>

                <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
                    <Button x:Name="BtnLang" Content="TR" Style="{StaticResource GhostBtn}" Height="24" Padding="9,0" Margin="0,0,8,0" FontSize="11"/>
                    <Button x:Name="BtnMin" Style="{StaticResource IconBtn}">
                        <Path Data="M 0,4 L 10,4" Stroke="#8B909E" StrokeThickness="1.3"/>
                    </Button>
                    <Button x:Name="BtnClose" Style="{StaticResource IconBtn}" Margin="2,0,0,0">
                        <Path Data="M 1,1 L 9,9 M 9,1 L 1,9" Stroke="#8B909E" StrokeThickness="1.3"/>
                    </Button>
                </StackPanel>
            </Grid>

            <Border Grid.Row="1" Background="#1B1D24"/>

            <Grid Grid.Row="2" Margin="16,14,16,12">
                <Grid.RowDefinitions>
                    <RowDefinition Height="34"/>
                    <RowDefinition Height="*"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <Grid Grid.Row="0" Margin="0,0,0,10">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>

                    <Border Grid.Column="0" Background="#14151A" BorderBrush="#23252E" BorderThickness="1" CornerRadius="6" Margin="0,0,8,0">
                        <Grid>
                            <TextBlock x:Name="TxtPlaceholder" Text="Oyun ara..." Foreground="#5F6472" Margin="10,0,0,0" VerticalAlignment="Center" FontSize="12.5" IsHitTestVisible="False"/>
                            <TextBox x:Name="TxtSearch" Background="Transparent" Foreground="#E4E6EB" CaretBrush="#E4E6EB" BorderThickness="0" Padding="9,0" VerticalContentAlignment="Center" FontSize="12.5"/>
                        </Grid>
                    </Border>

                    <Button x:Name="BtnRandom" Grid.Column="1" Content="Rastgele 100" Style="{StaticResource GhostBtn}" Padding="12,0" Margin="0,0,6,0"/>
                    <Button x:Name="BtnClear" Grid.Column="2" Content="Temizle" Style="{StaticResource GhostBtn}" Padding="10,0"/>
                </Grid>

                <Border Grid.Row="1" Background="#121317" BorderBrush="#1E2028" BorderThickness="1" CornerRadius="7">
                    <ListBox x:Name="LstGames" Background="Transparent" BorderThickness="0" Foreground="#E4E6EB"
                             ScrollViewer.HorizontalScrollBarVisibility="Disabled"
                             VirtualizingPanel.IsVirtualizing="True" VirtualizingPanel.VirtualizationMode="Recycling">
                        <ListBox.ItemContainerStyle>
                            <Style TargetType="ListBoxItem">
                                <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
                                <Setter Property="Padding" Value="10,6"/>
                                <Setter Property="Background" Value="Transparent"/>
                                <Setter Property="Template">
                                    <Setter.Value>
                                        <ControlTemplate TargetType="ListBoxItem">
                                            <Border x:Name="bd" Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}" CornerRadius="5" Margin="4,1">
                                                <ContentPresenter/>
                                            </Border>
                                            <ControlTemplate.Triggers>
                                                <Trigger Property="IsMouseOver" Value="True">
                                                    <Setter TargetName="bd" Property="Background" Value="#1A1C23"/>
                                                </Trigger>
                                            </ControlTemplate.Triggers>
                                        </ControlTemplate>
                                    </Setter.Value>
                                </Setter>
                            </Style>
                        </ListBox.ItemContainerStyle>
                        <ListBox.ItemTemplate>
                            <DataTemplate>
                                <Grid>
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="Auto"/>
                                        <ColumnDefinition Width="*"/>
                                        <ColumnDefinition Width="Auto"/>
                                    </Grid.ColumnDefinitions>
                                    <CheckBox IsChecked="{Binding IsSelected, Mode=TwoWay}" VerticalAlignment="Center" Margin="0,0,10,0"/>
                                    <TextBlock Grid.Column="1" Text="{Binding Name}" Foreground="#E4E6EB" FontSize="12.5" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                                    <TextBlock Grid.Column="2" Text="{Binding ExeName}" Foreground="#5F6472" FontFamily="Consolas" FontSize="11" VerticalAlignment="Center" Margin="12,0,0,0"/>
                                </Grid>
                            </DataTemplate>
                        </ListBox.ItemTemplate>
                    </ListBox>
                </Border>

                <StackPanel Grid.Row="2" Margin="0,10,0,0">
                    <Border Background="#1B1D24" Height="4" CornerRadius="2" Margin="0,0,0,7">
                        <Border x:Name="ProgFill" Background="#5865F2" Height="4" CornerRadius="2" HorizontalAlignment="Left" Width="0"/>
                    </Border>
                    <Grid>
                        <TextBlock x:Name="LblStatus" Text="Liste cekiliyor..." Foreground="#7E8494" FontFamily="Consolas" FontSize="11.5" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                        <TextBlock x:Name="LblCount" Text="0 secili" Foreground="#A5ABB8" FontSize="11.5" FontWeight="Medium" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                    </Grid>
                </StackPanel>
            </Grid>

            <Border Grid.Row="3" Background="#1B1D24"/>

            <Grid Grid.Row="4" Margin="16,0">
                <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                    <Border Background="#14151A" BorderBrush="#23252E" BorderThickness="1" CornerRadius="6" Width="46" Height="30">
                        <TextBox x:Name="TxtDur" Text="20" Background="Transparent" Foreground="#E4E6EB" CaretBrush="#E4E6EB" BorderThickness="0" HorizontalContentAlignment="Center" VerticalContentAlignment="Center" FontSize="12.5"/>
                    </Border>
                    <TextBlock x:Name="LblDur" Text="sn" Foreground="#6D7280" FontSize="12" VerticalAlignment="Center" Margin="7,0,0,0"/>
                </StackPanel>

                <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
                    <Button x:Name="BtnStop" Content="Durdur" Style="{StaticResource GhostBtn}" Width="88" Height="32" Margin="0,0,8,0" IsEnabled="False"/>
                    <Button x:Name="BtnStart" Content="Baslat" Style="{StaticResource PrimaryBtn}" Width="96" Height="32" IsEnabled="False"/>
                </StackPanel>
            </Grid>
        </Grid>
    </Border>
</Window>
"@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$win = [Windows.Markup.XamlReader]::Load($reader)

$titleBar = $win.FindName("TitleBar")
$btnLang = $win.FindName("BtnLang")
$btnMin = $win.FindName("BtnMin")
$btnClose = $win.FindName("BtnClose")
$txtSearch = $win.FindName("TxtSearch")
$txtPlaceholder = $win.FindName("TxtPlaceholder")
$btnRandom = $win.FindName("BtnRandom")
$btnClear = $win.FindName("BtnClear")
$lstGames = $win.FindName("LstGames")
$progFill = $win.FindName("ProgFill")
$lblStatus = $win.FindName("LblStatus")
$lblCount = $win.FindName("LblCount")
$lblDur = $win.FindName("LblDur")
$txtDur = $win.FindName("TxtDur")
$btnStart = $win.FindName("BtnStart")
$btnStop = $win.FindName("BtnStop")

function Update-Count {
    $c = ($script:AllGames | Where-Object { $_.IsSelected }).Count
    $lblCount.Text = (T "Selected") -f $c
}

function Apply-Language {
    $btnLang.Content = $script:Lang
    $txtPlaceholder.Text = T "Search"
    $btnRandom.Content = T "Random"
    $btnClear.Content = T "Clear"
    $lblDur.Text = T "Dur"
    $btnStart.Content = T "Start"
    $btnStop.Content = T "Stop"
    Update-Count
    if (-not $script:Running -and $script:AllGames.Count -gt 0) {
        $lblStatus.Text = (T "Ready") -f $script:AllGames.Count
    }
}

function Refresh-Filter {
    $q = $txtSearch.Text.Trim()
    $txtPlaceholder.Visibility = if ($q.Length -eq 0) { "Visible" } else { "Collapsed" }
    if ($q.Length -eq 0) {
        $lstGames.ItemsSource = $script:AllGames
    } else {
        $lstGames.ItemsSource = @($script:AllGames | Where-Object { $_.Name -like "*$q*" })
    }
}

function Cleanup-Current {
    if ($script:CurrentProc -and -not $script:CurrentProc.HasExited) {
        Stop-Process -Id $script:CurrentProc.Id -Force -ErrorAction SilentlyContinue
    }
    $script:CurrentProc = $null
    Remove-Item -Path $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
}

function Set-Progress($cur, $tot) {
    if ($tot -le 0) { $progFill.Width = 0; return }
    $ratio = [Math]::Min(1.0, [double]$cur / [double]$tot)
    $progFill.Width = [Math]::Round(606 * $ratio)
}

function Stop-Spoofing($msg) {
    $timer.Stop()
    Cleanup-Current
    $script:Running = $false
    $btnStart.IsEnabled = $true
    $btnStop.IsEnabled = $false
    $lstGames.IsEnabled = $true
    $btnRandom.IsEnabled = $true
    $btnClear.IsEnabled = $true
    $txtDur.IsEnabled = $true
    $lblStatus.Text = $msg
}

function Start-NextGame {
    Cleanup-Current
    if ($script:CurrentIndex -ge $script:Queue.Count) {
        Set-Progress 1 1
        Stop-Spoofing (T "Done")
        return
    }

    $game = $script:Queue[$script:CurrentIndex]
    $targetExe = Join-Path $script:TempDir $game.Path
    New-Item -ItemType Directory -Path (Split-Path $targetExe -Parent) -Force | Out-Null

    $dur = 20
    if ($txtDur.Text -match '^\d+$') { $dur = [Math]::Max(5, [Math]::Min(120, [int]$txtDur.Text)) }
    $script:RemainingSec = $dur

    if ($script:UseCustomDummy) {
        Copy-Item -Path $script:DummyBin -Destination $targetExe -Force
        $script:CurrentProc = Start-Process -FilePath $targetExe -WindowStyle Minimized -PassThru
    } else {
        Copy-Item -Path $script:FallbackExe -Destination $targetExe -Force
        $script:CurrentProc = Start-Process -FilePath $targetExe -ArgumentList "127.0.0.1 -n $($dur + 2)" -WindowStyle Minimized -PassThru
    }

    Set-Progress $script:CurrentIndex $script:Queue.Count
    $lblStatus.Text = (T "Playing") -f ($script:CurrentIndex + 1), $script:Queue.Count, $game.Name, $script:RemainingSec
}

$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromSeconds(1)
$timer.Add_Tick({
    if (-not $script:Running) { return }
    $script:RemainingSec--
    if ($script:RemainingSec -le 0) {
        $script:CurrentIndex++
        Start-NextGame
    } else {
        $game = $script:Queue[$script:CurrentIndex]
        $lblStatus.Text = (T "Playing") -f ($script:CurrentIndex + 1), $script:Queue.Count, $game.Name, $script:RemainingSec
    }
})

$searchTimer = New-Object System.Windows.Threading.DispatcherTimer
$searchTimer.Interval = [TimeSpan]::FromMilliseconds(150)
$searchTimer.Add_Tick({
    $searchTimer.Stop()
    Refresh-Filter
})

$titleBar.Add_MouseLeftButtonDown({ $win.DragMove() })
$btnMin.Add_Click({ $win.WindowState = "Minimized" })
$btnClose.Add_Click({ $win.Close() })
$btnLang.Add_Click({
    $script:LangIdx = ($script:LangIdx + 1) % $script:Langs.Count
    $script:Lang = $script:Langs[$script:LangIdx]
    Apply-Language
})
$txtSearch.Add_TextChanged({ $searchTimer.Stop(); $searchTimer.Start() })

$lstGames.AddHandler([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent, [System.Windows.RoutedEventHandler]{
    param($s, $e)
    if ($e.OriginalSource -is [System.Windows.Controls.CheckBox]) { Update-Count }
})

$btnRandom.Add_Click({
    foreach ($g in $script:AllGames) { $g.IsSelected = $false }
    $pick = $script:AllGames | Get-Random -Count ([Math]::Min(100, $script:AllGames.Count))
    foreach ($g in $pick) { $g.IsSelected = $true }
    $lstGames.Items.Refresh()
    Update-Count
})

$btnClear.Add_Click({
    foreach ($g in $script:AllGames) { $g.IsSelected = $false }
    $lstGames.Items.Refresh()
    Update-Count
})

$btnStart.Add_Click({
    $script:Queue = @($script:AllGames | Where-Object { $_.IsSelected })
    if ($script:Queue.Count -eq 0) {
        [System.Windows.MessageBox]::Show((T "NoSel"), "Spoofcord") | Out-Null
        return
    }
    $script:CurrentIndex = 0
    $script:Running = $true
    Set-Progress 0 $script:Queue.Count
    $btnStart.IsEnabled = $false
    $btnStop.IsEnabled = $true
    $lstGames.IsEnabled = $false
    $btnRandom.IsEnabled = $false
    $btnClear.IsEnabled = $false
    $txtDur.IsEnabled = $false
    Start-NextGame
    $timer.Start()
})

$btnStop.Add_Click({ Stop-Spoofing (T "Stopped") })

$win.Add_ContentRendered({
    Apply-Language
    $lblStatus.Text = T "Loading"
    $win.Dispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::Render)
    Ensure-DummyExe

    try {
        $useCache = (Test-Path $script:CacheFile) -and (((Get-Date) - (Get-Item $script:CacheFile).LastWriteTime).TotalHours -lt 24)
        $list = New-Object System.Collections.Generic.List[object]

        if ($useCache) {
            foreach ($line in [System.IO.File]::ReadAllLines($script:CacheFile, [System.Text.Encoding]::UTF8)) {
                $p = $line -split "`t", 2
                if ($p.Length -eq 2) {
                    $exeName = ($p[1] -split '[\\/]')[-1]
                    $list.Add([PSCustomObject]@{ Name = $p[0]; Path = $p[1]; ExeName = $exeName; IsSelected = $false })
                }
            }
        } else {
            $wc = New-Object System.Net.WebClient
            $wc.Encoding = [System.Text.Encoding]::UTF8
            $wc.Headers.Add("User-Agent", "Mozilla/5.0")
            $rawJson = $wc.DownloadString($script:ApiUrl)

            $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer
            $ser.MaxJsonLength = [int]::MaxValue
            $data = $ser.DeserializeObject($rawJson)

            $seen = [System.Collections.Generic.HashSet[string]]::new()
            foreach ($app in $data) {
                $name = $app["name"]
                if ([string]::IsNullOrWhiteSpace($name) -or -not $seen.Add($name)) { continue }
                $exes = $app["executables"]
                if (-not $exes) { continue }
                foreach ($exe in $exes) {
                    $isLauncher = $exe.ContainsKey("is_launcher") -and $exe["is_launcher"]
                    if ($exe["os"] -eq "win32" -and -not $isLauncher) {
                        $raw = ($exe["name"] -replace '^[\\/]+', '').Trim()
                        if ($raw.ToLower().EndsWith(".exe") -and $raw -notmatch '[\*\?"<>\|:]' -and $raw -notmatch '\.\.') {
                            $exeName = ($raw -split '[\\/]')[-1]
                            $list.Add([PSCustomObject]@{ Name = $name; Path = $raw; ExeName = $exeName; IsSelected = $false })
                            break
                        }
                    }
                }
            }
            $lines = $list | ForEach-Object { "$($_.Name)`t$($_.Path)" }
            [System.IO.File]::WriteAllLines($script:CacheFile, $lines, [System.Text.Encoding]::UTF8)
        }

        $script:AllGames = $list.ToArray()
        Refresh-Filter
        $lblStatus.Text = (T "Ready") -f $script:AllGames.Count
        $btnStart.IsEnabled = $true
    } catch {
        $lblStatus.Text = "Hata: $($_.Exception.Message)"
    }
})

$win.Add_Closing({
    $timer.Stop()
    Cleanup-Current
})

[void]$win.ShowDialog()