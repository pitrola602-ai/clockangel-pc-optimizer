# Clock Angel PC Optimizer
# Programa local de otimizacao, limpeza e seguranca para Windows.
# Acoes seguras: usa apenas ferramentas nativas do Windows e limpa apenas cache/temporarios.

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Drawing

$ErrorActionPreference = 'Stop'

function Get-IsAdmin {
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        $p = New-Object Security.Principal.WindowsPrincipal($id)
        return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { return $false }
}
$script:IsAdmin = Get-IsAdmin
$script:AdminUnlocked = $false
$script:LogLines = New-Object System.Collections.Generic.List[string]
$script:UiDispatcher = $null

function Write-Log([string]$Msg, [string]$Level = 'INFO') {
    $ts = (Get-Date).ToString('HH:mm:ss')
    $line = "[$ts][$Level] $Msg"
    $script:LogLines.Add($line) | Out-Null
    if ($script:LogLines.Count -gt 800) { $script:LogLines.RemoveAt(0) }
    $append = {
        if ($null -ne $script:LogBox) {
            $script:LogBox.AppendText($line + [Environment]::NewLine)
            $script:LogBox.ScrollToEnd()
        }
    }.GetNewClosure()
    if ($null -ne $script:UiDispatcher -and -not $script:UiDispatcher.CheckAccess()) {
        try { $script:UiDispatcher.Invoke([action]$append) } catch { }
    } else {
        & $append
    }
}

function Format-Bytes([double]$Bytes) {
    if ($Bytes -lt 0) { $Bytes = 0 }
    $units = @('B','KB','MB','GB','TB')
    $i = 0; $v = [double]$Bytes
    while ($v -ge 1024 -and $i -lt $units.Count - 1) { $v = $v / 1024; $i++ }
    return ('{0:N2} {1}' -f $v, $units[$i])
}

function Get-FolderSize([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return 0.0 }
    try {
        $sum = 0L
        $enum = [System.IO.Directory]::EnumerateFiles($Path, '*', [System.IO.SearchOption]::AllDirectories)
        foreach ($f in $enum) {
            try { $sum += ([System.IO.FileInfo]$f).Length } catch { }
        }
        return [double]$sum
    } catch {
        try {
            $sum = (Get-ChildItem -LiteralPath $Path -Force -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
            if ($null -eq $sum) { return 0.0 }
            return [double]$sum
        } catch { return 0.0 }
    }
}

function Clear-FolderContents([string]$Path, [string]$Pattern = '*') {
    $removed = 0
    $freed = 0.0
    if (-not (Test-Path -LiteralPath $Path)) { return @{Removed=0; Freed=0.0} }
    $items = @()
    try { $items = Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue -Filter $Pattern } catch { $items = @() }
    foreach ($it in $items) {
        try {
            $size = 0.0
            if ($it.PSIsContainer) {
                $size = Get-FolderSize $it.FullName
                Remove-Item -LiteralPath $it.FullName -Recurse -Force -ErrorAction Stop
            } else {
                $size = [double]$it.Length
                Remove-Item -LiteralPath $it.FullName -Force -ErrorAction Stop
            }
            $removed++
            $freed += $size
        } catch { }
    }
    return @{Removed=$removed; Freed=$freed}
}

# -------------------- UI (XAML) --------------------
[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Clock Angel PC Optimizer" Height="820" Width="1320" MinHeight="740" MinWidth="1080"
        WindowStartupLocation="CenterScreen" Background="#0A1018" FontFamily="Consolas"
        TextOptions.TextFormattingMode="Display" TextOptions.TextRenderingMode="Aliased"
        UseLayoutRounding="True" SnapsToDevicePixels="True">
  <Window.Resources>
    <!-- Pixel font global (nitido/leve) -->
    <Style TargetType="{x:Type TextBlock}">
      <Setter Property="FontFamily" Value="Consolas"/>
      <Setter Property="TextOptions.TextFormattingMode" Value="Display"/>
      <Setter Property="TextOptions.TextRenderingMode" Value="Aliased"/>
      <Setter Property="SnapsToDevicePixels" Value="True"/>
    </Style>
    <Style TargetType="{x:Type Control}">
      <Setter Property="FontFamily" Value="Consolas"/>
      <Setter Property="TextOptions.TextFormattingMode" Value="Display"/>
      <Setter Property="SnapsToDevicePixels" Value="True"/>
    </Style>
    <Style TargetType="{x:Type Button}">
      <Setter Property="FontFamily" Value="Consolas"/>
      <Setter Property="TextOptions.TextFormattingMode" Value="Display"/>
      <Setter Property="TextOptions.TextRenderingMode" Value="Aliased"/>
      <Setter Property="SnapsToDevicePixels" Value="True"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
    </Style>

    <Style TargetType="{x:Type Label}">
      <Setter Property="FontFamily" Value="Consolas"/>
      <Setter Property="TextOptions.TextFormattingMode" Value="Display"/>
      <Setter Property="SnapsToDevicePixels" Value="True"/>
    </Style>
    <SolidColorBrush x:Key="Bg" Color="#0A1018"/>
    <SolidColorBrush x:Key="Panel" Color="#121B28"/>
    <SolidColorBrush x:Key="Card" Color="#162233"/>
    <SolidColorBrush x:Key="Card2" Color="#111C2A"/>
    <SolidColorBrush x:Key="Line" Color="#24364C"/>
    <SolidColorBrush x:Key="Text" Color="#ECF4FB"/>
    <SolidColorBrush x:Key="Muted" Color="#97AFC7"/>
    <SolidColorBrush x:Key="Accent" Color="#7FE6C5"/>
    <SolidColorBrush x:Key="Accent2" Color="#8EC5FF"/>
    <SolidColorBrush x:Key="OnAccent" Color="#07261D"/>
    <SolidColorBrush x:Key="OnDanger" Color="#2A0A0D"/>
    <SolidColorBrush x:Key="Warn" Color="#FFCC7A"/>
    <SolidColorBrush x:Key="Danger" Color="#FF8A96"/>
    <SolidColorBrush x:Key="Good" Color="#8FF0C6"/>
    <SolidColorBrush x:Key="Bg0" Color="#0B1220"/>
    <SolidColorBrush x:Key="Bg1" Color="#101A2A"/>
    <SolidColorBrush x:Key="Bg2" Color="#0C1622"/>
    <SolidColorBrush x:Key="SidebarTop" Color="#151F2E"/>
    <SolidColorBrush x:Key="SidebarBottom" Color="#101925"/>
    <SolidColorBrush x:Key="PanelAlt" Color="#121B27"/>
    <SolidColorBrush x:Key="CardAltBrush" Color="#101A27"/>
    <SolidColorBrush x:Key="InputBg" Color="#0F1824"/>
    <SolidColorBrush x:Key="LogBg" Color="#0A121B"/>
    <SolidColorBrush x:Key="HeroA" Color="#18314D"/>
    <SolidColorBrush x:Key="HeroB" Color="#13243A"/>
    <SolidColorBrush x:Key="HeroLine" Color="#2B4D73"/>
    <SolidColorBrush x:Key="NavHover" Color="#1D3148"/>
    <SolidColorBrush x:Key="NavActive" Color="#1A2D42"/>
    <SolidColorBrush x:Key="NavActiveLine" Color="#355274"/>
    <SolidColorBrush x:Key="BtnHover" Color="#1F334A"/>
    <SolidColorBrush x:Key="BtnPress" Color="#223A55"/>
    <SolidColorBrush x:Key="AccentSoft" Color="#2A6F96"/>
    <Color x:Key="AccentColor">#7FE6C5</Color>
    <Color x:Key="Accent2Color">#8EC5FF</Color>
    <SolidColorBrush x:Key="GoodBrush" Color="#8FF0C6"/>
    <SolidColorBrush x:Key="LineBrush" Color="#24364C"/>
    <DropShadowEffect x:Key="GlowCyan" Color="#78D7FF" BlurRadius="14" ShadowDepth="0" Opacity="0.28"/>
    <DropShadowEffect x:Key="GlowPurple" Color="#A78BFA" BlurRadius="16" ShadowDepth="0" Opacity="0.18"/>

    <Style x:Key="CardBorder" TargetType="Border">
      <Setter Property="Background" Value="{DynamicResource Card}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Line}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="16"/>
      <Setter Property="Padding" Value="16"/>
      <Setter Property="SnapsToDevicePixels" Value="True"/>
    </Style>

    <Style x:Key="NavBtn" TargetType="Button">
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="14,10"/>
      <Setter Property="Margin" Value="0,0,0,6"/>
      <Setter Property="HorizontalContentAlignment" Value="Left"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="12" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Left" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="bd" Property="Background" Value="{DynamicResource NavHover}"/>
                <Setter TargetName="bd" Property="BorderBrush" Value="{DynamicResource Accent2}"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="bd" Property="Background" Value="{DynamicResource BtnPress}"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.55"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="NavBtnActive" TargetType="Button" BasedOn="{StaticResource NavBtn}">
      <Setter Property="Background" Value="{DynamicResource NavActive}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource NavActiveLine}"/>
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
    </Style>

    <Style x:Key="PrimaryBtn" TargetType="Button">
      <Setter Property="Foreground" Value="{DynamicResource OnAccent}"/>
      <Setter Property="Background" Value="{DynamicResource Accent}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Accent}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="14,10"/>
      <Setter Property="Margin" Value="0,0,8,8"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="12" Padding="{TemplateBinding Padding}">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Opacity" Value="0.92"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="bd" Property="Opacity" Value="0.82"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.55"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>

    <Style x:Key="GhostBtn" TargetType="Button" BasedOn="{StaticResource PrimaryBtn}">
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="Background" Value="{DynamicResource Card2}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Line}"/>
    </Style>
    <Style x:Key="DangerBtn" TargetType="Button" BasedOn="{StaticResource PrimaryBtn}">
      <Setter Property="Foreground" Value="{DynamicResource OnDanger}"/>
      <Setter Property="Background" Value="{DynamicResource Danger}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Danger}"/>
    </Style>

    <Style TargetType="TextBox">
      <Setter Property="FontFamily" Value="Consolas"/>
      <Setter Property="TextOptions.TextFormattingMode" Value="Display"/>
      <Setter Property="TextOptions.TextRenderingMode" Value="Aliased"/>
      <Setter Property="SnapsToDevicePixels" Value="True"/>
      <Setter Property="Background" Value="{DynamicResource InputBg}"/>
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Line}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="10,8"/>
      <Setter Property="CaretBrush" Value="{DynamicResource Text}"/>
    </Style>
    <Style TargetType="PasswordBox">
      <Setter Property="Background" Value="{DynamicResource InputBg}"/>
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Line}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="10,8"/>
    </Style>
    <Style TargetType="ComboBox">
      <Setter Property="FontFamily" Value="Consolas"/>
      <Setter Property="Background" Value="{DynamicResource InputBg}"/>
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Line}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="8,6"/>
      <Setter Property="SnapsToDevicePixels" Value="True"/>
      <Setter Property="ScrollViewer.HorizontalScrollBarVisibility" Value="Auto"/>
      <Setter Property="ScrollViewer.VerticalScrollBarVisibility" Value="Auto"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBox">
            <Grid>
              <ToggleButton x:Name="ToggleButton"
                            Focusable="False"
                            ClickMode="Press"
                            IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}"
                            Background="{TemplateBinding Background}"
                            BorderBrush="{TemplateBinding BorderBrush}"
                            BorderThickness="{TemplateBinding BorderThickness}">
                <ToggleButton.Template>
                  <ControlTemplate TargetType="ToggleButton">
                    <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="8">
                      <Grid>
                        <Grid.ColumnDefinitions>
                          <ColumnDefinition/>
                          <ColumnDefinition Width="28"/>
                        </Grid.ColumnDefinitions>
                        <Border Grid.Column="1" Background="Transparent" CornerRadius="0,8,8,0">
                          <Path Data="M 0 0 L 4 4 L 8 0" Stroke="{DynamicResource Text}" StrokeThickness="1.6" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                      </Grid>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True">
                        <Setter TargetName="Bd" Property="BorderBrush" Value="{DynamicResource Accent2}"/>
                      </Trigger>
                      <Trigger Property="IsChecked" Value="True">
                        <Setter TargetName="Bd" Property="BorderBrush" Value="{DynamicResource Accent}"/>
                      </Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <ContentPresenter x:Name="ContentSite"
                                IsHitTestVisible="False"
                                Content="{TemplateBinding SelectionBoxItem}"
                                ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"
                                ContentTemplateSelector="{TemplateBinding ItemTemplateSelector}"
                                Margin="10,0,30,0"
                                VerticalAlignment="Center"
                                HorizontalAlignment="Left"
                                TextElement.Foreground="{TemplateBinding Foreground}"/>
              <Popup x:Name="PART_Popup"
                     Placement="Bottom"
                     IsOpen="{TemplateBinding IsDropDownOpen}"
                     AllowsTransparency="True"
                     Focusable="False"
                     PopupAnimation="Fade">
                <Grid x:Name="DropDown" SnapsToDevicePixels="True" MinWidth="{TemplateBinding ActualWidth}" MaxHeight="{TemplateBinding MaxDropDownHeight}">
                  <Border x:Name="DropDownBorder" Background="{DynamicResource Card}" BorderBrush="{DynamicResource Line}" BorderThickness="1" CornerRadius="10" Padding="4" Margin="0,4,0,0">
                    <ScrollViewer Margin="0" SnapsToDevicePixels="True">
                      <StackPanel IsItemsHost="True" KeyboardNavigation.DirectionalNavigation="Contained"/>
                    </ScrollViewer>
                  </Border>
                </Grid>
              </Popup>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Opacity" Value="0.55"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ComboBoxItem">
      <Setter Property="FontFamily" Value="Consolas"/>
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Padding" Value="8,6"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBoxItem">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}" CornerRadius="6" Margin="2,1">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="{DynamicResource NavHover}"/>
                <Setter Property="Foreground" Value="{DynamicResource Text}"/>
              </Trigger>
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="{DynamicResource NavActive}"/>
                <Setter Property="Foreground" Value="{DynamicResource Text}"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Opacity" Value="0.55"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ProgressBar">
      <Setter Property="Background" Value="{DynamicResource InputBg}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Line}"/>
      <Setter Property="Foreground" Value="{DynamicResource Accent}"/>
    </Style>
    <Style TargetType="CheckBox">
      <Setter Property="FontFamily" Value="Consolas"/>
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Margin" Value="0,4,0,4"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="SnapsToDevicePixels" Value="True"/>
    </Style>
    <Style TargetType="ToolTip">
      <Setter Property="Background" Value="{DynamicResource PanelAlt}"/>
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource LineBrush}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="8,6"/>
    </Style>
    <Style TargetType="ListBoxItem">
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Padding" Value="6,4"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" CornerRadius="6" Padding="{TemplateBinding Padding}" SnapsToDevicePixels="True">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="{DynamicResource NavHover}"/>
              </Trigger>
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="{DynamicResource NavActive}"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Grid x:Name="RootGrid">
    <Grid Margin="16">
    <Grid.ColumnDefinitions>
      <ColumnDefinition Width="250"/>
      <ColumnDefinition Width="16"/>
      <ColumnDefinition Width="*"/>
    </Grid.ColumnDefinitions>

    <Border x:Name="SidebarBorder" Grid.Column="0" Background="{DynamicResource Panel}" BorderBrush="{DynamicResource Line}" BorderThickness="1" CornerRadius="20" Padding="16">
      <Grid>
        <Grid.RowDefinitions>
          <RowDefinition Height="Auto"/>
          <RowDefinition Height="Auto"/>
          <RowDefinition Height="*"/>
          <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <StackPanel Grid.Row="0" Margin="4,4,4,18">
          <StackPanel Orientation="Horizontal" Margin="0,0,0,10">
            <Grid Width="50" Height="50" Margin="0,0,12,0">
              <Ellipse x:Name="LogoRing" Fill="{DynamicResource Accent2}" Opacity="0.22"/>
              <Ellipse Margin="3">
                <Ellipse.Fill>
                  <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
                    <GradientStop x:Name="LogoGradA" Color="#7FE6C5" Offset="0"/>
                    <GradientStop x:Name="LogoGradB" Color="#8EC5FF" Offset="1"/>
                  </LinearGradientBrush>
                </Ellipse.Fill>
                <Ellipse.Effect><DropShadowEffect x:Name="LogoGlowFx" Color="#8FE7FF" BlurRadius="10" ShadowDepth="0" Opacity="0.22"/></Ellipse.Effect>
              </Ellipse>
              <Ellipse Margin="7" Stroke="#C0FFFFFF" StrokeThickness="1.2" Fill="#16000000"/>
              <Path Data="M 10,0 L 12,7 L 20,8 L 13,12 L 15,20 L 10,15 L 5,20 L 7,12 L 0,8 L 8,7 Z"
                    Fill="#FFFFFFFF" Stretch="Uniform" Width="18" Height="18" HorizontalAlignment="Center" VerticalAlignment="Center" Opacity="0.95"/>
              <Canvas HorizontalAlignment="Right" VerticalAlignment="Bottom" Width="15" Height="15" Margin="0,0,0,0">
                <Ellipse Width="15" Height="15" Fill="{DynamicResource GoodBrush}" Stroke="#0B1220" StrokeThickness="1.5"/>
                <TextBlock Text="&#x2713;" Foreground="{DynamicResource Bg}" FontSize="9" FontWeight="Bold" Canvas.Left="3" Canvas.Top="0"/>
              </Canvas>
            </Grid>
            <StackPanel VerticalAlignment="Center">
              <TextBlock Text="Clock Angel" FontSize="20" FontWeight="Bold" Foreground="{DynamicResource Text}"/>
              <TextBlock Text="PC Optimizer" FontSize="12" Foreground="{DynamicResource Muted}" Margin="0,1,0,0"/>
              <TextBlock Text="desempenho &#x2022; limpeza &#x2022; controle" FontSize="9" Foreground="{DynamicResource Muted}" Margin="0,3,0,0"/>
            </StackPanel>
          </StackPanel>
          <TextBlock Text="Otimizacao, limpeza, RAM e seguranca local para Windows." Foreground="{DynamicResource Muted}" FontSize="12" TextWrapping="Wrap"/>
        </StackPanel>
        <Border Grid.Row="1" Background="{DynamicResource Card2}" CornerRadius="14" BorderBrush="{DynamicResource LineBrush}" BorderThickness="1" Padding="12" Margin="0,0,0,16">
          <StackPanel>
            <TextBlock Text="Pontuacao" Foreground="{DynamicResource Muted}" FontSize="11" Margin="0,0,0,6"/>
            <TextBlock x:Name="SideScore" Text="--" Foreground="{DynamicResource Accent}" FontSize="30" FontWeight="Bold"/>
            <TextBlock x:Name="SideScoreLabel" Text="Aguardando analise" Foreground="{DynamicResource Text}" FontSize="12" TextWrapping="Wrap"/>
          </StackPanel>
        </Border>
        <Grid Grid.Row="2">
          <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
          </Grid.RowDefinitions>
          <TextBlock Grid.Row="0" Text="NAVEGACAO" Foreground="{DynamicResource Muted}" FontSize="11" FontWeight="SemiBold" Margin="6,0,0,8"/>
          <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Padding="0,0,2,0">
            <StackPanel>
              <Button x:Name="NavDashboard" Style="{StaticResource NavBtnActive}" Content="  Painel"/>
              <Button x:Name="NavOptimize" Style="{StaticResource NavBtn}" Content="  Otimizacao"/>
              <Button x:Name="NavRam" Style="{StaticResource NavBtn}" Content="  RAM (Regedit)"/>
              <Button x:Name="NavSecurity" Style="{StaticResource NavBtn}" Content="  Seguranca"/>
              <Button x:Name="NavStartup" Style="{StaticResource NavBtn}" Content="  Inicializacao"/>
              <Button x:Name="NavPerformance" Style="{StaticResource NavBtn}" Content="  Desempenho+"/>
              <Button x:Name="NavCmd" Style="{StaticResource NavBtn}" Content="  CMD / Rede"/>
              <Button x:Name="NavInternet" Style="{StaticResource NavBtn}" Content="  Internet"/>
              <Button x:Name="NavDrivers" Style="{StaticResource NavBtn}" Content="  Drivers / GPU"/>
              <Button x:Name="NavAdmin" Style="{StaticResource NavBtn}" Content="  Admin"/>
            </StackPanel>
          </ScrollViewer>
        </Grid>
        <StackPanel Grid.Row="3" Margin="4,8,4,0">
          <!-- status admin oculto (mantido para binding do codigo) -->
          <TextBlock x:Name="AdminStatusText" Visibility="Collapsed" Text="Administrador: ..." />
          <TextBlock x:Name="AdminUnlockText" Visibility="Collapsed" Text="Painel Admin: bloqueado" />
        </StackPanel>
      </Grid>
    </Border>

    <Grid Grid.Column="2">
      <Grid.RowDefinitions>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="*"/>
        <RowDefinition x:Name="LogRowDef" Height="130" MinHeight="48"/>
      </Grid.RowDefinitions>

      <Border x:Name="HeaderCard" Grid.Row="0" Background="{DynamicResource Panel}" BorderBrush="{DynamicResource Line}" BorderThickness="1" CornerRadius="20" Padding="18" Margin="0,0,0,12">
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <StackPanel>
            <TextBlock x:Name="PageTitle" Text="Painel" FontSize="28" FontWeight="Bold" Foreground="{DynamicResource Text}"/>
            <TextBlock x:Name="PageSubtitle" Text="Visao geral do PC, pontuacao e acoes rapidas." Foreground="{DynamicResource Muted}" FontSize="13" Margin="0,4,0,0" TextWrapping="Wrap"/>
          </StackPanel>
          <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
            <Border Background="{DynamicResource Card2}" CornerRadius="12" BorderBrush="{DynamicResource LineBrush}" BorderThickness="1" Padding="10,6" Margin="0,0,10,0">
              <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                <TextBlock Text="Tema" Foreground="{DynamicResource Muted}" FontSize="11" VerticalAlignment="Center" Margin="0,0,8,0"/>
                <ComboBox x:Name="ThemeCombo" Width="132" Height="30" SelectedIndex="0">
                  <ComboBoxItem Content="Azul (padrao)"/>
                  <ComboBoxItem Content="Vermelho"/>
                  <ComboBoxItem Content="Verde"/>
                  <ComboBoxItem Content="Roxo"/>
                </ComboBox>
              </StackPanel>
            </Border>
            <Border Background="{DynamicResource Card2}" CornerRadius="12" BorderBrush="{DynamicResource LineBrush}" BorderThickness="1" Padding="12,8" Margin="0,0,10,0">
              <StackPanel><TextBlock Text="PC" Foreground="{DynamicResource Muted}" FontSize="10"/><TextBlock x:Name="HeaderPcName" Text="-" Foreground="{DynamicResource Text}" FontSize="12" FontWeight="SemiBold"/></StackPanel>
            </Border>
            <Button x:Name="BtnScanTop" Style="{StaticResource PrimaryBtn}" Content="Analisar agora" Margin="0"/>
          </StackPanel>
        </Grid>
      </Border>
      <!-- CONTENT + LOG -->
      <Grid Grid.Row="1" ClipToBounds="True" Panel.ZIndex="0">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>

        <!-- DASHBOARD PAGE -->
        <ScrollViewer x:Name="PageDashboard" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
          <StackPanel>
            <Grid Margin="0,0,0,14">
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/>
              </Grid.ColumnDefinitions>
              <Border Grid.Column="0" Style="{StaticResource CardBorder}" Margin="0,0,10,0">
                <StackPanel><TextBlock Text="CPU" Foreground="{DynamicResource Muted}" FontSize="12"/><TextBlock x:Name="CpuValue" Text="--" Foreground="{DynamicResource Text}" FontSize="28" FontWeight="Bold" Margin="0,6,0,2"/><TextBlock x:Name="CpuSub" Text="uso atual" Foreground="{DynamicResource Muted}" FontSize="12"/></StackPanel>
              </Border>
              <Border Grid.Column="1" Style="{StaticResource CardBorder}" Margin="0,0,10,0">
                <StackPanel><TextBlock Text="RAM" Foreground="{DynamicResource Muted}" FontSize="12"/><TextBlock x:Name="RamValue" Text="--" Foreground="{DynamicResource Text}" FontSize="28" FontWeight="Bold" Margin="0,6,0,2"/><TextBlock x:Name="RamSub" Text="uso de memoria" Foreground="{DynamicResource Muted}" FontSize="12" TextWrapping="Wrap"/></StackPanel>
              </Border>
              <Border Grid.Column="2" Style="{StaticResource CardBorder}" Margin="0,0,10,0">
                <StackPanel><TextBlock Text="DISCO C:" Foreground="{DynamicResource Muted}" FontSize="12"/><TextBlock x:Name="DiskValue" Text="--" Foreground="{DynamicResource Text}" FontSize="28" FontWeight="Bold" Margin="0,6,0,2"/><TextBlock x:Name="DiskSub" Text="espaco livre" Foreground="{DynamicResource Muted}" FontSize="12" TextWrapping="Wrap"/></StackPanel>
              </Border>
              <Border Grid.Column="3" Style="{StaticResource CardBorder}" Margin="0,0,10,0">
                <StackPanel><TextBlock Text="GPU" Foreground="{DynamicResource Muted}" FontSize="12"/><TextBlock x:Name="GpuValue" Text="--" Foreground="{DynamicResource Text}" FontSize="18" FontWeight="Bold" Margin="0,10,0,2" TextWrapping="Wrap"/><TextBlock x:Name="GpuSub" Text="placa de video" Foreground="{DynamicResource Muted}" FontSize="12" TextWrapping="Wrap"/></StackPanel>
              </Border>
              <Border Grid.Column="4" Style="{StaticResource CardBorder}" Margin="0,0,10,0">
                <StackPanel><TextBlock Text="TEMP" Foreground="{DynamicResource Muted}" FontSize="12"/><TextBlock x:Name="TempValue" Text="--" Foreground="{DynamicResource Text}" FontSize="28" FontWeight="Bold" Margin="0,6,0,2"/><TextBlock x:Name="TempSub" Text="temporarios" Foreground="{DynamicResource Muted}" FontSize="12" TextWrapping="Wrap"/></StackPanel>
              </Border>
              <Border Grid.Column="5" Style="{StaticResource CardBorder}">
                <StackPanel><TextBlock Text="SAUDE" Foreground="{DynamicResource Muted}" FontSize="12"/><TextBlock x:Name="ScoreValue" Text="--" Foreground="{DynamicResource Accent}" FontSize="28" FontWeight="Bold" Margin="0,6,0,2"/><ProgressBar x:Name="ScoreBar" Height="8" Minimum="0" Maximum="100" Value="0" Margin="0,6,0,6" Foreground="{DynamicResource Accent}" Background="{DynamicResource InputBg}" BorderBrush="{DynamicResource Line}"/><TextBlock x:Name="ScoreLabel" Text="Aguardando analise" Foreground="{DynamicResource Muted}" FontSize="11" TextWrapping="Wrap"/></StackPanel>
              </Border>
            </Grid>

            <Grid Margin="0,0,0,14">
              <Grid.ColumnDefinitions><ColumnDefinition Width="2*"/><ColumnDefinition Width="14"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
              <Border Grid.Column="0" Style="{StaticResource CardBorder}">
                <StackPanel>
                  <TextBlock Text="Acoes rapidas" FontSize="18" FontWeight="SemiBold" Foreground="{DynamicResource Text}"/>
                  <TextBlock Text="Escolha um modo ou execute uma acao direta. Tudo roda localmente no Windows." Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,4,0,14" TextWrapping="Wrap"/>
                  <WrapPanel>
                    <Button x:Name="BtnQuickClean" Style="{StaticResource PrimaryBtn}" Content="Limpeza rapida"/>
                    <Button x:Name="BtnFullOptimize" Style="{StaticResource GhostBtn}" Content="Otimizacao completa"/>
                    <Button x:Name="BtnGameMode" Style="{StaticResource GhostBtn}" Content="Modo jogos"/>
                    <Button x:Name="BtnOpenRamPage" Style="{StaticResource GhostBtn}" Content="Criar Regedit RAM"/>
                    <Button x:Name="BtnSecurityCheck" Style="{StaticResource GhostBtn}" Content="Verificar seguranca"/>
                  </WrapPanel>
                  <Border Background="{DynamicResource Card2}" CornerRadius="12" BorderBrush="{DynamicResource LineBrush}" BorderThickness="1" Padding="12" Margin="0,6,0,0">
                    <StackPanel>
                      <TextBlock Text="O que o modo rapido faz" Foreground="{DynamicResource Text}" FontWeight="SemiBold" FontSize="12"/>
                      <TextBlock Text="Limpa TEMP do usuario + Windows TEMP + cache DNS + atualiza o painel. Seguro e rapido." Foreground="{DynamicResource Muted}" FontSize="12" TextWrapping="Wrap" Margin="0,4,0,0"/>
                    </StackPanel>
                  </Border>
                </StackPanel>
              </Border>
              <Border Grid.Column="2" Style="{StaticResource CardBorder}">
                <StackPanel>
                  <TextBlock Text="Informacoes do sistema" FontSize="18" FontWeight="SemiBold" Foreground="{DynamicResource Text}"/>
                  <TextBlock Text="Resumo local do seu PC." Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,4,0,12"/>
                  <TextBlock x:Name="SysInfo" Text="Carregando..." Foreground="{DynamicResource Text}" FontSize="12" TextWrapping="Wrap" LineHeight="20"/>
                  <Border Background="{DynamicResource Card2}" CornerRadius="10" BorderBrush="{DynamicResource Line}" BorderThickness="1" Padding="10" Margin="0,12,0,0">
                    <StackPanel>
                      <TextBlock Text="GPU detectada" Foreground="{DynamicResource Muted}" FontSize="11"/>
                      <TextBlock x:Name="GpuNameText" Text="Detectando..." Foreground="{DynamicResource Text}" FontSize="12" FontWeight="SemiBold" TextWrapping="Wrap" Margin="0,4,0,0"/>
                      <TextBlock x:Name="GpuDriverText" Text="" Foreground="{DynamicResource Muted}" FontSize="11" TextWrapping="Wrap" Margin="0,2,0,0"/>
                    </StackPanel>
                  </Border>
                </StackPanel>
              </Border>
            </Grid>

            <Border Style="{StaticResource CardBorder}">
              <StackPanel>
                <TextBlock Text="Recomendacoes" FontSize="18" FontWeight="SemiBold" Foreground="{DynamicResource Text}"/>
                <TextBlock x:Name="RecommendationsText" Text="Rode uma analise para ver recomendacoes." Foreground="{DynamicResource Text}" FontSize="12" TextWrapping="Wrap" Margin="0,8,0,0" LineHeight="20"/>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>

        <!-- OPTIMIZE PAGE -->
        <ScrollViewer x:Name="PageOptimize" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
          <StackPanel>
            <Grid>
              <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="14"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
              <Border Grid.Column="0" Style="{StaticResource CardBorder}">
                <StackPanel>
                  <TextBlock Text="Modos de otimizacao" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Text}"/>
                  <TextBlock Text="Escolha um perfil. Cada modo executa um conjunto seguro de acoes." Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,4,0,14" TextWrapping="Wrap"/>
                  <WrapPanel>
                    <Button x:Name="BtnModeQuick" Style="{StaticResource PrimaryBtn}" Content="Rapido"/>
                    <Button x:Name="BtnModeFull" Style="{StaticResource GhostBtn}" Content="Completo"/>
                    <Button x:Name="BtnModeGame" Style="{StaticResource GhostBtn}" Content="Jogos"/>
                    <Button x:Name="BtnModeNet" Style="{StaticResource GhostBtn}" Content="Rede/DNS"/>
                  </WrapPanel>
                  <Border Background="{DynamicResource Card2}" CornerRadius="12" BorderBrush="{DynamicResource LineBrush}" BorderThickness="1" Padding="12" Margin="0,8,0,0">
                    <StackPanel>
                      <TextBlock x:Name="ModeTitle" Text="Modo Rapido" Foreground="{DynamicResource Text}" FontWeight="SemiBold" FontSize="13"/>
                      <TextBlock x:Name="ModeDesc" Text="Limpa temporarios do usuario e Windows, limpa DNS e atualiza status. Ideal para o dia a dia." Foreground="{DynamicResource Muted}" FontSize="12" TextWrapping="Wrap" Margin="0,6,0,0"/>
                    </StackPanel>
                  </Border>
                </StackPanel>
              </Border>
              <Border Grid.Column="2" Style="{StaticResource CardBorder}">
                <StackPanel>
                  <TextBlock Text="Limpeza de arquivos" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Text}"/>
                  <TextBlock Text="Selecione o que limpar. Apenas cache/temporarios." Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,4,0,12" TextWrapping="Wrap"/>
                  <CheckBox x:Name="ChkUserTemp" Content="Temporarios do usuario (%TEMP%)" IsChecked="True"/>
                  <CheckBox x:Name="ChkWinTemp" Content="Temporarios do Windows (C:WindowsTemp)" IsChecked="True"/>
                  <CheckBox x:Name="ChkThumbs" Content="Cache de miniaturas (Explorer)" IsChecked="True"/>
                  <CheckBox x:Name="ChkPrefetch" Content="Prefetch (requer Administrador)" IsChecked="False"/>
                  <CheckBox x:Name="ChkRecycle" Content="Esvaziar Lixeira" IsChecked="False"/>
                  <CheckBox x:Name="ChkDns" Content="Limpar cache DNS" IsChecked="True"/>
                  <CheckBox x:Name="ChkWUCache" Content="Cache do Windows Update (requer Admin)" IsChecked="False"/>
                  <WrapPanel Margin="0,10,0,0">
                    <Button x:Name="BtnCleanTemp" Style="{StaticResource PrimaryBtn}" Content="Limpar selecionados"/>
                    <Button x:Name="BtnEmptyRecycle" Style="{StaticResource DangerBtn}" Content="Esvaziar Lixeira"/>
                    <Button x:Name="BtnFlushDns" Style="{StaticResource GhostBtn}" Content="Limpar DNS"/>
                  </WrapPanel>
                </StackPanel>
              </Border>
            </Grid>

            <Border Style="{StaticResource CardBorder}" Margin="0,14,0,0">
              <StackPanel>
                <TextBlock Text="Energia e desempenho" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Text}"/>
                <TextBlock Text="Ajustes nativos do Windows para melhorar resposta e desempenho." Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,4,0,12" TextWrapping="Wrap"/>
                <WrapPanel>
                  <Button x:Name="BtnPowerHigh" Style="{StaticResource GhostBtn}" Content="Ativar Alto desempenho"/>
                  <Button x:Name="BtnPowerBalanced" Style="{StaticResource GhostBtn}" Content="Ativar Equilibrado"/>
                  <Button x:Name="BtnPowerSaver" Style="{StaticResource GhostBtn}" Content="Ativar Economia"/>
                  <Button x:Name="BtnOpenPower" Style="{StaticResource GhostBtn}" Content="Abrir Opcoes de energia"/>
                  <Button x:Name="BtnOpenStorage" Style="{StaticResource GhostBtn}" Content="Abrir Armazenamento"/>
                </WrapPanel>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>

        <!-- RAM PAGE -->
        <ScrollViewer x:Name="PageRam" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
          <StackPanel>
            <Grid>
              <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="14"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
              <Border Grid.Column="0" Style="{StaticResource CardBorder}">
                <StackPanel>
                  <TextBlock Text="Regedit para otimizar RAM" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Text}"/>
                  <TextBlock Text="Gera um arquivo .reg seguro que ajusta o gerenciamento de memoria do Windows (cache/NTFS). Nao cria RAM fisica, mas pode melhorar a resposta do sistema." Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,4,0,14" TextWrapping="Wrap"/>
                  <TextBlock Text="Quantidade de RAM do PC" Foreground="{DynamicResource Muted}" FontSize="12"/>
                  <ComboBox x:Name="RamProfileCombo">
                    <ComboBoxItem Content="2 GB" Tag="2"/>
                    <ComboBoxItem Content="4 GB" Tag="4"/>
                    <ComboBoxItem Content="6 GB" Tag="6"/>
                    <ComboBoxItem Content="8 GB" Tag="8" IsSelected="True"/>
                    <ComboBoxItem Content="12 GB" Tag="12"/>
                    <ComboBoxItem Content="16 GB" Tag="16"/>
                    <ComboBoxItem Content="24 GB" Tag="24"/>
                    <ComboBoxItem Content="32 GB" Tag="32"/>
                    <ComboBoxItem Content="64 GB" Tag="64"/>
                  </ComboBox>
                  <CheckBox x:Name="ChkRamDisableExecutive" Content="DisablePagingExecutive = 1 (manter drivers/kernel na RAM)" IsChecked="True"/>
                  <CheckBox x:Name="ChkRamLargeSystemCache" Content="LargeSystemCache = 0 (melhor para PC de uso geral/jogos)" IsChecked="True"/>
                  <CheckBox x:Name="ChkRamNtfs" Content="Otimizar memoria NTFS (NtfsMemoryUsage=1)" IsChecked="True"/>
                  <WrapPanel Margin="0,10,0,0">
                    <Button x:Name="BtnCreateReg" Style="{StaticResource PrimaryBtn}" Content="Gerar arquivo .reg"/>
                    <Button x:Name="BtnApplyReg" Style="{StaticResource GhostBtn}" Content="Aplicar .reg (Admin)"/>
                    <Button x:Name="BtnOpenRegFolder" Style="{StaticResource GhostBtn}" Content="Abrir pasta"/>
                  </WrapPanel>
                  <TextBlock x:Name="RamStatusText" Text="Nenhum .reg gerado ainda." Foreground="{DynamicResource Muted}" FontSize="12" TextWrapping="Wrap" Margin="0,8,0,0"/>
                </StackPanel>
              </Border>
              <Border Grid.Column="2" Style="{StaticResource CardBorder}">
                <StackPanel>
                  <TextBlock Text="O que sera aplicado" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Text}"/>
                  <TextBlock Text="Visualizacao do perfil selecionado." Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,4,0,12" TextWrapping="Wrap"/>
                  <Border Background="{DynamicResource Card2}" CornerRadius="12" BorderBrush="{DynamicResource Line}" BorderThickness="1" Padding="12">
                    <TextBlock x:Name="RamPreviewText" Text="Selecione um perfil..." Foreground="{DynamicResource Text}" FontSize="12" TextWrapping="Wrap" LineHeight="20"/>
                  </Border>
                  <Border Background="{DynamicResource Card2}" CornerRadius="12" BorderBrush="{DynamicResource Warn}" BorderThickness="1" Padding="12" Margin="0,12,0,0">
                    <StackPanel>
                      <TextBlock Text="Aviso importante" Foreground="{DynamicResource Warn}" FontWeight="SemiBold" FontSize="12"/>
                      <TextBlock Text="Esses tweaks sao conservadores e seguros. E recomendado criar um ponto de restauracao antes. Aplique o .reg e reinicie o PC. Se quiser desfazer, use o arquivo _REVERTER.reg gerado junto." Foreground="{DynamicResource Text}" FontSize="12" TextWrapping="Wrap" Margin="0,6,0,0"/>
                    </StackPanel>
                  </Border>
                </StackPanel>
              </Border>
            </Grid>
          </StackPanel>
        </ScrollViewer>

        <!-- SECURITY PAGE -->
        <ScrollViewer x:Name="PageSecurity" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
          <StackPanel>
            <Grid>
              <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="14"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
              <Border Grid.Column="0" Style="{StaticResource CardBorder}">
                <StackPanel>
                  <TextBlock Text="Seguranca (Windows Defender)" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Text}"/>
                  <TextBlock Text="Verifica status do Defender e permite executar verificacao rapida." Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,4,0,14" TextWrapping="Wrap"/>
                  <WrapPanel>
                    <Button x:Name="BtnDefenderStatus" Style="{StaticResource PrimaryBtn}" Content="Verificar status"/>
                    <Button x:Name="BtnDefenderScan" Style="{StaticResource GhostBtn}" Content="Verificacao rapida"/>
                    <Button x:Name="BtnOpenDefender" Style="{StaticResource GhostBtn}" Content="Abrir Seguranca do Windows"/>
                    <Button x:Name="BtnOpenUpdate" Style="{StaticResource GhostBtn}" Content="Abrir Windows Update"/>
                  </WrapPanel>
                  <Border Background="{DynamicResource Card2}" CornerRadius="12" BorderBrush="{DynamicResource LineBrush}" BorderThickness="1" Padding="12" Margin="0,8,0,0">
                    <TextBlock x:Name="SecurityStatusText" Text="Status ainda nao verificado." Foreground="{DynamicResource Text}" FontSize="12" TextWrapping="Wrap" LineHeight="20"/>
                  </Border>
                </StackPanel>
              </Border>
              <Border Grid.Column="2" Style="{StaticResource CardBorder}">
                <StackPanel>
                  <TextBlock Text="Recomendacoes de seguranca" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Text}"/>
                  <TextBlock Foreground="{DynamicResource Text}" FontSize="12" TextWrapping="Wrap" Margin="0,10,0,0" LineHeight="20"
                    Text="• Mantenha a Protecao em tempo real ativada.&#10;• Atualize o Windows e as definicoes do Defender.&#10;• Rode uma verificacao rapida semanalmente.&#10;• Evite executar otimizadores desconhecidos: este programa usa apenas comandos nativos.&#10;• Revise apps de inicializacao suspeitos."/>
                </StackPanel>
              </Border>
            </Grid>
          </StackPanel>
        </ScrollViewer>

        <!-- STARTUP PAGE -->
        <ScrollViewer x:Name="PageStartup" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
          <StackPanel>
            <Border Style="{StaticResource CardBorder}">
              <StackPanel>
                <TextBlock Text="Apps de inicializacao" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Text}"/>
                <TextBlock Text="Lista itens que iniciam com o Windows (registro e pasta Startup). Para desativar com seguranca, use o Gerenciador de Tarefas/Configuracoes." Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,4,0,14" TextWrapping="Wrap"/>
                <WrapPanel>
                  <Button x:Name="BtnRefreshStartup" Style="{StaticResource PrimaryBtn}" Content="Atualizar lista"/>
                  <Button x:Name="BtnOpenTaskMgr" Style="{StaticResource GhostBtn}" Content="Abrir Gerenciador de Tarefas"/>
                  <Button x:Name="BtnOpenStartupSettings" Style="{StaticResource GhostBtn}" Content="Abrir Config. Inicializacao"/>
                </WrapPanel>
                <Border Background="{DynamicResource Card2}" CornerRadius="12" BorderBrush="{DynamicResource LineBrush}" BorderThickness="1" Padding="10" Margin="0,10,0,0">
                  <ListBox x:Name="StartupList" Height="320" Background="{DynamicResource Card2}" Foreground="{DynamicResource Text}" BorderThickness="0"/>
                </Border>
                <TextBlock x:Name="StartupHint" Text="Nenhuma leitura ainda." Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,8,0,0" TextWrapping="Wrap"/>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>

        <!-- PERFORMANCE PAGE -->
        <ScrollViewer x:Name="PagePerformance" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
          <StackPanel>
            <Border Style="{StaticResource CardBorder}" Margin="0,0,0,14">
              <StackPanel>
                <TextBlock Text="CPU / Nucleos" FontSize="20" FontWeight="Bold" Foreground="{DynamicResource Text}"/>
                <TextBlock Text="Verifique quantos nucleos seu PC tem e ative todos os nucleos no boot (remove limite do Windows/boot)." Foreground="{DynamicResource Muted}" Margin="0,6,0,12" TextWrapping="Wrap"/>
                <WrapPanel Margin="0,0,0,8">
                  <Button x:Name="BtnCheckCores" Style="{StaticResource PrimaryBtn}" Content="Verificar nucleos"/>
                  <Button x:Name="BtnRefreshCores" Style="{StaticResource GhostBtn}" Content="Atualizar"/>
                  <Button x:Name="BtnEnableAllCores" Style="{StaticResource GhostBtn}" Content="Ativar todos os nucleos (boot)"/>
                  <Button x:Name="BtnResetCores" Style="{StaticResource GhostBtn}" Content="Restaurar padrao (boot)"/>
                  <Button x:Name="BtnOpenMsconfig" Style="{StaticResource GhostBtn}" Content="Abrir msconfig"/>
                  <Button x:Name="BtnOpenAdvancedBoot" Style="{StaticResource GhostBtn}" Content="Boot avancado"/>
                </WrapPanel>
                <TextBlock x:Name="CoreCountLabel" Text="Nucleos: (nao verificado)" Foreground="{DynamicResource Text}" TextWrapping="Wrap"/>
                <TextBlock x:Name="CoresInfo" Text="Clique em 'Verificar nucleos' para ver o status." Foreground="{DynamicResource Text}" TextWrapping="Wrap" Margin="0,4,0,0"/>
                <Border Background="{DynamicResource Card2}" CornerRadius="10" BorderBrush="{DynamicResource LineBrush}" BorderThickness="1" Padding="10" Margin="0,10,0,0">
                  <StackPanel>
                    <TextBlock Text="Plano de nucleos (boot)" Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,0,0,6"/>
                    <WrapPanel VerticalAlignment="Center">
                      <TextBlock Text="Limite:" Foreground="{DynamicResource Text}" VerticalAlignment="Center" Margin="0,0,8,0"/>
                      <ComboBox x:Name="CoreLimitCombo" Width="160" SelectedIndex="0">
                        <ComboBoxItem Content="Padrao (todos)"/>
                        <ComboBoxItem Content="2"/>
                        <ComboBoxItem Content="4"/>
                        <ComboBoxItem Content="6"/>
                        <ComboBoxItem Content="8"/>
                      </ComboBox>
                      <Button x:Name="BtnSaveCorePlan" Style="{StaticResource GhostBtn}" Content="Salvar plano" Margin="8,0,0,0"/>
                      <Button x:Name="BtnApplyCorePlan" Style="{StaticResource PrimaryBtn}" Content="Aplicar plano" Margin="0,0,0,0"/>
                      <Button x:Name="BtnResetCorePlan" Style="{StaticResource GhostBtn}" Content="Remover limite"/>
                    </WrapPanel>
                    <TextBlock x:Name="CorePlanStatus" Text="Plano: nenhum aplicado." Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,8,0,0" TextWrapping="Wrap"/>
                  </StackPanel>
                </Border>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource CardBorder}" Margin="0,0,0,14">
              <StackPanel>
                <TextBlock Text="Perfil do Windows (Admin local)" FontSize="20" FontWeight="Bold" Foreground="{DynamicResource Text}"/>
                <TextBlock Text="Torna sua conta de usuario atual Administrador local (requer executar este programa como Administrador). Use com cuidado." Foreground="{DynamicResource Muted}" Margin="0,6,0,12" TextWrapping="Wrap"/>
                <WrapPanel Margin="0,0,0,8">
                  <Button x:Name="BtnMakeAdmin" Style="{StaticResource DangerBtn}" Content="Tornar minha conta Admin"/>
                  <Button x:Name="BtnCheckAdmin" Style="{StaticResource GhostBtn}" Content="Verificar minha conta"/>
                </WrapPanel>
                <TextBlock x:Name="AdminProfileText" Text="Perfil: (nao verificado)" Foreground="{DynamicResource Text}" TextWrapping="Wrap"/>
                <TextBlock x:Name="AdminAccountInfo" Text="Status da conta: (nao verificado)" Foreground="{DynamicResource Text}" TextWrapping="Wrap" Margin="0,4,0,0"/>
                <TextBlock x:Name="AdminActionStatus" Text="" Foreground="{DynamicResource Muted}" FontSize="12" TextWrapping="Wrap" Margin="0,4,0,0"/>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>

        <!-- CMD / INTERNET PAGE -->
        <ScrollViewer x:Name="PageCmd" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
          <StackPanel>
            <Border Style="{StaticResource CardBorder}" Margin="0,0,0,14">
              <StackPanel>
                <TextBlock Text="Comandos CMD (Desempenho / Reparo)" FontSize="20" FontWeight="Bold" Foreground="{DynamicResource Text}"/>
                <TextBlock Text="Execute comandos nativos do Windows para melhorar desempenho e corrigir sistema. Alguns exigem Administrador e podem demorar." Foreground="{DynamicResource Muted}" Margin="0,6,0,12" TextWrapping="Wrap"/>
                <WrapPanel Margin="0,0,0,8">
                  <Button x:Name="BtnCmdSfc" Style="{StaticResource PrimaryBtn}" Content="SFC /scannow"/>
                  <Button x:Name="BtnCmdDism" Style="{StaticResource GhostBtn}" Content="DISM RestoreHealth"/>
                  <Button x:Name="BtnCmdTemp" Style="{StaticResource GhostBtn}" Content="Limpar TEMP (CMD)"/>
                  <Button x:Name="BtnCmdFlushDns" Style="{StaticResource GhostBtn}" Content="Flush DNS"/>
                  <Button x:Name="BtnCmdWsreset" Style="{StaticResource GhostBtn}" Content="WSReset (Store cache)"/>
                </WrapPanel>
                <TextBlock x:Name="CmdHint" Text="Saida/resumo aparece no log abaixo." Foreground="{DynamicResource Muted}" TextWrapping="Wrap"/>

                <Border Background="{DynamicResource Card2}" CornerRadius="10" BorderBrush="{DynamicResource LineBrush}" BorderThickness="1" Padding="10" Margin="0,12,0,0">
                  <StackPanel>
                    <TextBlock Text="Comando personalizado" Foreground="{DynamicResource Text}" FontWeight="SemiBold" Margin="0,0,0,6"/>
                    <WrapPanel Margin="0,0,0,8">
                      <TextBlock Text="Preset:" Foreground="{DynamicResource Muted}" VerticalAlignment="Center" Margin="0,0,8,0"/>
                      <ComboBox x:Name="CmdPresetCombo" Width="260" SelectedIndex="0">
                        <ComboBoxItem Content="ipconfig /all"/>
                        <ComboBoxItem Content="ping 8.8.8.8 -n 4"/>
                        <ComboBoxItem Content="sfc /scannow"/>
                        <ComboBoxItem Content="chkdsk /scan"/>
                      </ComboBox>
                      <Button x:Name="CmdRunBtn" Style="{StaticResource PrimaryBtn}" Content="Executar" Margin="8,0,0,0"/>
                    </WrapPanel>
                    <TextBox x:Name="CmdInput" Height="34" Text="ipconfig /all" FontFamily="Consolas" FontSize="12" Foreground="{DynamicResource Text}" Background="{DynamicResource InputBg}" BorderBrush="{DynamicResource Line}" Padding="8,6"/>
                    <TextBlock Text="Saida:" Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,8,0,4"/>
                    <TextBox x:Name="CmdOutput" Height="140" Text="" IsReadOnly="True" TextWrapping="Wrap" AcceptsReturn="True" VerticalScrollBarVisibility="Auto" FontFamily="Consolas" FontSize="12" Foreground="{DynamicResource Text}" Background="{DynamicResource InputBg}" BorderBrush="{DynamicResource Line}" Padding="8"/>
                  </StackPanel>
                </Border>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource CardBorder}" Margin="0,0,0,14">
              <StackPanel>
                <TextBlock Text="Internet (Otimizar / Reverter)" FontSize="20" FontWeight="Bold" Foreground="{DynamicResource Text}"/>
                <TextBlock Text="Otimizacao segura de rede (TCP/DNS). Se der erro ou piorar, use 'Restaurar internet' para voltar ao padrao." Foreground="{DynamicResource Muted}" Margin="0,6,0,12" TextWrapping="Wrap"/>
                <WrapPanel Margin="0,0,0,8">
                  <Button x:Name="BtnNetOptimize" Style="{StaticResource PrimaryBtn}" Content="Otimizar internet"/>
                  <Button x:Name="BtnNetReset" Style="{StaticResource DangerBtn}" Content="Restaurar internet (reset)"/>
                  <Button x:Name="BtnNetRenew" Style="{StaticResource GhostBtn}" Content="Renovar IP"/>
                  <Button x:Name="BtnNetInfo" Style="{StaticResource GhostBtn}" Content="Ver info de rede"/>
                </WrapPanel>
                <TextBlock x:Name="NetStatusText" Text="Status: pronto." Foreground="{DynamicResource Text}" TextWrapping="Wrap"/>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>

        <!-- INTERNET PAGE -->
        <ScrollViewer x:Name="PageInternet" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
          <StackPanel>
            <Border Style="{StaticResource CardBorder}" Margin="0,0,0,14">
              <StackPanel>
                <TextBlock Text="Internet / Rede" FontSize="20" FontWeight="Bold" Foreground="{DynamicResource Text}"/>
                <TextBlock Text="Otimize ou restaure configuracoes de rede. O reset reverte para o padrao do Windows (pode exigir reiniciar o PC)." Foreground="{DynamicResource Muted}" Margin="0,6,0,12" TextWrapping="Wrap"/>
                <WrapPanel Margin="0,0,0,8">
                  <Button x:Name="BtnInternetOptimize" Style="{StaticResource PrimaryBtn}" Content="Otimizar internet"/>
                  <Button x:Name="BtnInternetReset" Style="{StaticResource DangerBtn}" Content="Restaurar internet (reset)"/>
                  <Button x:Name="BtnInternetTest" Style="{StaticResource GhostBtn}" Content="Testar conexao"/>
                  <Button x:Name="BtnOpenNetSettings" Style="{StaticResource GhostBtn}" Content="Abrir config. de rede"/>
                </WrapPanel>
                <TextBlock x:Name="InternetStatus" Text="Status: pronto." Foreground="{DynamicResource Text}" TextWrapping="Wrap"/>
                <TextBlock Text="Nota: 'Restaurar internet (reset)' desfaz as otimizacoes e volta ao padrao." Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,8,0,0" TextWrapping="Wrap"/>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>

        <!-- DRIVERS / GPU PAGE -->
        <ScrollViewer x:Name="PageDrivers" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
          <StackPanel>
            <Border Style="{StaticResource CardBorder}" Margin="0,0,0,14">
              <StackPanel>
                <TextBlock Text="Drivers / GPU" FontSize="20" FontWeight="Bold" Foreground="{DynamicResource Text}"/>
                <TextBlock Text="Identifique sua placa de video e abra o site oficial para baixar o driver certo. Atualizar o driver da GPU melhora desempenho, estabilidade e compatibilidade com jogos." Foreground="{DynamicResource Muted}" Margin="0,6,0,12" TextWrapping="Wrap"/>
                <WrapPanel Margin="0,0,0,8">
                  <Button x:Name="BtnDetectGpu" Style="{StaticResource PrimaryBtn}" Content="Detectar GPU"/>
                  <Button x:Name="BtnOpenGpuDriver" Style="{StaticResource GhostBtn}" Content="Abrir site do driver"/>
                  <Button x:Name="BtnCopyGpu" Style="{StaticResource GhostBtn}" Content="Copiar nome da GPU"/>
                </WrapPanel>
                <TextBlock x:Name="GpuStatus" Text="GPU detectada: (clique em Detectar GPU)" Foreground="{DynamicResource Text}" FontSize="13" TextWrapping="Wrap" Margin="0,4,0,0"/>
                <TextBlock x:Name="GpuDriverHint" Text="Dica: escolha o driver 'Game Ready' (NVIDIA) ou 'Adrenalin' (AMD) para jogos." Foreground="{DynamicResource Muted}" FontSize="12" TextWrapping="Wrap" Margin="0,4,0,0"/>
              </StackPanel>
            </Border>

            <Border Style="{StaticResource CardBorder}" Margin="0,0,0,14">
              <StackPanel>
                <TextBlock Text="Driver Booster (todos os drivers)" FontSize="20" FontWeight="Bold" Foreground="{DynamicResource Text}"/>
                <TextBlock Text="O Driver Booster (IObit) verifica e atualiza drivers do PC todo (placa de video, audio, rede, chipset, etc.) em poucos cliques. Util para manter tudo atualizado sem procurar um por um." Foreground="{DynamicResource Muted}" Margin="0,6,0,12" TextWrapping="Wrap"/>
                <Border Background="{DynamicResource Card2}" CornerRadius="12" BorderBrush="{DynamicResource Line}" BorderThickness="1" Padding="12" Margin="0,0,0,10">
                  <StackPanel>
                    <TextBlock Text="Como usar (passo a passo)" Foreground="{DynamicResource Text}" FontWeight="SemiBold" FontSize="13"/>
                    <TextBlock Foreground="{DynamicResource Muted}" FontSize="12" TextWrapping="Wrap" Margin="0,6,0,0" LineHeight="20"
                      Text="1. Clique em 'Abrir site do Driver Booster' e baixe a versao Free/Pro no site oficial.&#10;2. Instale e abra o programa.&#10;3. Clique em 'Scan' para ele detectar drivers desatualizados.&#10;4. Clique em 'Update Now' para atualizar (pode pedir reiniciar o PC)."/>
                  </StackPanel>
                </Border>
                <Border Background="{DynamicResource Card2}" CornerRadius="12" BorderBrush="{DynamicResource HeroLine}" BorderThickness="1" Padding="12" Margin="0,0,0,10">
                  <StackPanel>
                    <TextBlock Text="Ativacao (dica)" Foreground="{DynamicResource Text}" FontWeight="SemiBold" FontSize="13"/>
                    <TextBlock Foreground="{DynamicResource Muted}" FontSize="12" TextWrapping="Wrap" Margin="0,6,0,0" LineHeight="20"
                      Text="Para ativar a versao Pro, pesquise no YouTube por 'Driver Booster chave de ativacao' ou 'Driver Booster license key'. Sempre tem chaves atualizadas funcionando nos videos/comentarios. Copie a chave e cole no Driver Booster em: Menu &gt; Enter Code."/>
                  </StackPanel>
                </Border>
                <WrapPanel>
                  <Button x:Name="BtnOpenDriverBooster" Style="{StaticResource PrimaryBtn}" Content="Abrir site do Driver Booster"/>
                  <Button x:Name="BtnOpenDriverBoosterKeys" Style="{StaticResource GhostBtn}" Content="Procurar chave no YouTube"/>
                </WrapPanel>
                <TextBlock Text="Aviso: use o Driver Booster por sua conta e risco. Prefira baixar sempre do site oficial." Foreground="{DynamicResource Muted}" FontSize="11" TextWrapping="Wrap" Margin="0,8,0,0"/>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>

        <!-- ADMIN PAGE -->
        <ScrollViewer x:Name="PageAdmin" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
          <StackPanel>
            <Border Style="{StaticResource CardBorder}" Margin="0,0,0,14">
              <StackPanel>
                <TextBlock Text="Modo Admin (painel interno)" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Text}"/>
                <TextBlock Text="Este modo desbloqueia o prompt interno do programa e a descricao tecnica do que ele faz. (Diferente do Administrador do Windows.)" Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,4,0,14" TextWrapping="Wrap"/>
                <StackPanel Orientation="Horizontal" VerticalAlignment="Bottom">
                  <StackPanel Width="240">
                    <TextBlock Text="Senha" Foreground="{DynamicResource Muted}" FontSize="12"/>
                    <PasswordBox x:Name="AdminPasswordBox"/>
                  </StackPanel>
                  <Button x:Name="BtnAdminUnlock" Style="{StaticResource PrimaryBtn}" Content="Desbloquear" Margin="8,18,8,10"/>
                  <Button x:Name="BtnAdminLock" Style="{StaticResource GhostBtn}" Content="Bloquear" Margin="0,18,0,10"/>
                </StackPanel>
                <TextBlock x:Name="AdminGateStatus" Text="Status: bloqueado." Foreground="{DynamicResource Warn}" FontSize="12" TextWrapping="Wrap"/>
              </StackPanel>
            </Border>

            <Border x:Name="AdminContent" Style="{StaticResource CardBorder}" Visibility="Collapsed">
              <StackPanel>
                <TextBlock Text="Prompt interno do programa" FontSize="18" FontWeight="SemiBold" Foreground="{DynamicResource Text}"/>
                <TextBlock Text="Informacao interna solicitada (visivel apenas apos desbloqueio)." Foreground="{DynamicResource Muted}" FontSize="12" Margin="0,4,0,10" TextWrapping="Wrap"/>
                <TextBox x:Name="AdminPromptBox" IsReadOnly="True" TextWrapping="Wrap" AcceptsReturn="True" VerticalScrollBarVisibility="Auto" Height="180" FontFamily="Consolas" FontSize="12"/>
                <TextBlock Text="O que o programa faz" FontSize="18" FontWeight="SemiBold" Foreground="{DynamicResource Text}" Margin="0,14,0,0"/>
                <TextBox x:Name="AdminWhatBox" IsReadOnly="True" TextWrapping="Wrap" AcceptsReturn="True" VerticalScrollBarVisibility="Auto" Height="220" FontFamily="Consolas" FontSize="12"/>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>
      </Grid>

      <!-- LOG -->
      <Border x:Name="LogPanel" Grid.Row="2" Background="{DynamicResource Panel}" BorderBrush="{DynamicResource Line}" BorderThickness="1" CornerRadius="16" Padding="12" Margin="0,10,0,0" Panel.ZIndex="1">
        <Grid>
          <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="28"/><RowDefinition Height="*"/></Grid.RowDefinitions>
          <Grid Grid.Row="0" Margin="0,0,0,4">
            <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
              <TextBlock Text="Log de atividades" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource Text}" VerticalAlignment="Center"/>
              <Border Background="{DynamicResource Card2}" CornerRadius="8" Padding="8,3" Margin="10,0,0,0" BorderBrush="{DynamicResource Line}" BorderThickness="1">
                <TextBlock x:Name="ActionHint" Text="Pronto." Foreground="{DynamicResource Muted}" FontSize="11" TextWrapping="NoWrap" TextTrimming="CharacterEllipsis" MaxWidth="520"/>
              </Border>
            </StackPanel>
            <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
              <Button x:Name="BtnToggleLog" Style="{StaticResource GhostBtn}" Content="Ocultar log" Margin="0,0,8,0" Padding="10,6"/>
              <Button x:Name="BtnCopyLog" Style="{StaticResource GhostBtn}" Content="Copiar" Margin="0,0,8,0" Padding="10,6"/>
              <Button x:Name="BtnClearLog" Style="{StaticResource GhostBtn}" Content="Limpar" Margin="0" Padding="10,6"/>
            </StackPanel>
          </Grid>
          <!-- Pet lane (pixel pet walks here; changes with theme) -->
          <Border Grid.Row="1" Margin="0,0,0,4" Background="#00000000" CornerRadius="6" ClipToBounds="True">
            <Grid>
              <Border VerticalAlignment="Bottom" Height="2" Background="{DynamicResource Line}" Opacity="0.45" Margin="0,0,0,2"/>
              <Canvas x:Name="PetCanvas" Height="28" ClipToBounds="True" SnapsToDevicePixels="True">
                <Canvas x:Name="PetSprite" Width="28" Height="28" Canvas.Left="8" Canvas.Top="0">
                  <Image x:Name="PetImage" Width="28" Height="28" Stretch="Uniform" RenderOptions.BitmapScalingMode="NearestNeighbor" SnapsToDevicePixels="True"/>
                </Canvas>
              </Canvas>
            </Grid>
          </Border>
          <TextBox x:Name="LogBox" Grid.Row="2" IsReadOnly="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" AcceptsReturn="True" FontFamily="Consolas" FontSize="12" Background="{DynamicResource LogBg}" Foreground="{DynamicResource Text}"/>
        </Grid>
      </Border>
    </Grid>
  </Grid>
    <!-- FX overlay (glow + click particles) -->
    <Canvas x:Name="FxCanvas" IsHitTestVisible="False" Panel.ZIndex="99">
      <Ellipse x:Name="MouseGlow" Width="120" Height="120" Opacity="0.0" IsHitTestVisible="False">
        <Ellipse.Fill>
          <RadialGradientBrush>
            <GradientStop Color="#70B0E6FF" Offset="0"/>
            <GradientStop Color="#308EC5FF" Offset="0.45"/>
            <GradientStop Color="#000078D7" Offset="1"/>
          </RadialGradientBrush>
        </Ellipse.Fill>
        <Ellipse.Effect>
          <BlurEffect Radius="12"/>
        </Ellipse.Effect>
      </Ellipse>
    </Canvas>
  </Grid>
</Window>
"@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)
$script:UiDispatcher = $window.Dispatcher

# find named elements
$names = @(
  'ThemeCombo','BtnToggleLog','LogPanel','LogRowDef',
  'SideScore','SideScoreLabel','AdminStatusText','AdminUnlockText','PageTitle','PageSubtitle','HeaderPcName','BtnScanTop',
  'NavDashboard','NavOptimize','NavRam','NavSecurity','NavStartup','NavPerformance','NavCmd','NavAdmin',
  'PageDashboard','PageOptimize','PageRam','PageSecurity','PageStartup','PagePerformance','PageCmd','PageInternet','PageDrivers','PageAdmin',
  'CpuValue','CpuSub','RamValue','RamSub','DiskValue','DiskSub','TempValue','TempSub','ScoreValue','ScoreBar','ScoreLabel','SysInfo','RecommendationsText',
  'BtnQuickClean','BtnFullOptimize','BtnGameMode','BtnOpenRamPage','BtnSecurityCheck',
  'BtnModeQuick','BtnModeFull','BtnModeGame','BtnModeNet','ModeTitle','ModeDesc',
  'ChkUserTemp','ChkWinTemp','ChkThumbs','ChkPrefetch','ChkRecycle','ChkDns','ChkWUCache',
  'BtnCleanTemp','BtnEmptyRecycle','BtnFlushDns','BtnPowerHigh','BtnPowerBalanced','BtnPowerSaver','BtnOpenPower','BtnOpenStorage',
  'RamProfileCombo','ChkRamDisableExecutive','ChkRamLargeSystemCache','ChkRamNtfs','BtnCreateReg','BtnApplyReg','BtnOpenRegFolder','RamStatusText','RamPreviewText',
  'BtnDefenderStatus','BtnDefenderScan','BtnOpenDefender','BtnOpenUpdate','SecurityStatusText',
  'BtnCheckStartup','BtnOpenStartupSettings','BtnOpenTaskMgr','StartupList','StartupHint',
  'BtnCheckCores','BtnEnableAllCores','BtnResetCores','BtnOpenMsconfig','CoresInfo','BtnMakeAdmin','BtnCheckAdmin','AdminAccountInfo',
  'BtnCmdSfc','BtnCmdDism','BtnCmdTemp','BtnCmdFlushDns','BtnCmdWsreset','CmdHint','BtnNetOptimize','BtnNetReset','BtnNetRenew','BtnNetInfo','NetStatusText',
  'FxCanvas','RootGrid',
  'AdminPasswordBox','BtnAdminUnlock','BtnAdminLock','AdminGateStatus','AdminContent','AdminPromptBox','AdminWhatBox',
    'CmdRunBtn','BtnRefreshCores','BtnOpenAdvancedBoot','BtnSaveCorePlan','BtnApplyCorePlan','BtnResetCorePlan','BtnInternetOptimize','BtnInternetReset','BtnInternetTest','BtnOpenNetSettings','BtnOpenDriverBooster','BtnOpenAmdDriver','BtnOpenIntelDriver','BtnOpenNvidiaDriver','BtnDetectGpu','BtnOpenYtActivation','BtnCmd1','BtnCmd2','BtnCmd3','BtnCmd4','BtnCmd5','BtnCmd6','BtnCmd7','BtnCmd8','BtnCmdRun','BtnCmdOpenCmd','BtnOpenUserAccounts','BtnOpenUAC','BtnOpenStartupApps','PageInternet','PageDrivers','NavPerf','NavInternet','NavDrivers','GpuValue','GpuNameText','GpuStatus','CoreCountLabel','CoreLimitCombo','CorePlanStatus','AdminProfileText','AdminActionStatus','InternetStatus','CmdPresetCombo','CmdInput','CmdOutput',
  'ActionHint','BtnCopyLog','BtnClearLog','LogBox'
)
foreach ($n in $names) { Set-Variable -Name $n -Value ($window.FindName($n)) -Scope Script }
# Auto-resolve any named XAML controls not listed above (prevents null Add_Click on missing names)
try {
  $xamlText = if ($xaml -is [xml]) { $xaml.OuterXml } else { [string]$xaml }
  $xamlNames = [regex]::Matches($xamlText, 'x:Name="([^"]+)"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique
  foreach ($xn in $xamlNames) {
    $existing = Get-Variable -Name $xn -Scope Script -ErrorAction SilentlyContinue
    if (-not $existing -or $null -eq $existing.Value) {
      $found = $window.FindName($xn)
      if ($null -ne $found) { Set-Variable -Name $xn -Value $found -Scope Script }
    }
  }
} catch { }
$script:LogBox = $LogBox
function Invoke-OptimizeAll {
  Set-UiBusy $true
  try {
    Write-Log "=== OTIMIZACAO COMPLETA (SEGURA) ==="
    Update-Dashboard | Out-Null
    $beforeTemp = Get-TempEstimate
    Write-Log "Temporarios antes: $(Format-Bytes $beforeTemp)"

    if ($ChkUserTemp.IsChecked -or $ChkWinTemp.IsChecked -or $ChkPrefetch.IsChecked -or $ChkThumbs.IsChecked) {
      $targets = Get-TempTargets | Where-Object { $_.Enabled }
      $totalRemoved = 0
      $totalFreed = 0.0
      foreach ($t in $targets) {
        if ($t.Name -eq 'Prefetch' -and -not $script:IsAdmin) { Write-Log "Prefetch ignorado (requer Admin)." 'WARN'; continue }
        if (-not (Test-Path -LiteralPath $t.Path)) { continue }
        Write-Log "Limpando: $($t.Name) ..."
        $pattern = if ($t.Pattern) { $t.Pattern } else { '*' }
        $r = Clear-FolderContents -Path $t.Path -Pattern $pattern
        $totalRemoved += [int]$r.Removed
        $totalFreed += [double]$r.Freed
        Write-Log "$($t.Name): $($r.Removed) itens, $(Format-Bytes $r.Freed) liberados." 'OK'
      }
      if ($ChkThumbs.IsChecked) {
        $explorer = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Explorer'
        if (Test-Path -LiteralPath $explorer) {
          $r2 = Clear-FolderContents -Path $explorer -Pattern 'iconcache_*.db'
          if ($r2.Removed -gt 0) {
            $totalRemoved += $r2.Removed
            $totalFreed += $r2.Freed
            Write-Log "Icon cache: $($r2.Removed) itens, $(Format-Bytes $r2.Freed)." 'OK'
          }
        }
      }
      Write-Log "Total limpeza: $totalRemoved itens, $(Format-Bytes $totalFreed) liberados." 'OK'
    }

    if ($ChkRecycle.IsChecked) {
      try { Clear-RecycleBin -Force -ErrorAction Stop; Write-Log "Lixeira esvaziada." 'OK' }
      catch { Write-Log "Lixeira: ja vazia ou sem acesso." 'WARN' }
    }
    if ($ChkDns.IsChecked) {
      $out = ipconfig /flushdns 2>&1 | Out-String
      if ($LASTEXITCODE -eq 0) { Write-Log "Cache DNS limpo." 'OK' } else { Write-Log "Falha ao limpar DNS." 'WARN' }
    }
    if ($ChkWUCache.IsChecked) {
      if (-not $script:IsAdmin) { Write-Log "Cache do Windows Update ignorado (requer Admin)." 'WARN' }
      else {
        try {
          Write-Log "Limpando cache do Windows Update (SoftwareDistribution\Download)..."
          $wu = 'C:\Windows\SoftwareDistribution\Download'
          if (Test-Path $wu) {
            $r = Clear-FolderContents -Path $wu -Pattern '*'
            Write-Log "Windows Update cache: $($r.Removed) itens, $(Format-Bytes $r.Freed) liberados." 'OK'
          } else { Write-Log "Pasta do Windows Update nao encontrada." 'WARN' }
        } catch {
          Write-Log "Nao foi possivel limpar cache do Windows Update: $($_.Exception.Message)" 'WARN'
        }
      }
    }
    if ($ChkPower.IsChecked) {
      $high = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
      powercfg /setactive $high 2>&1 | Out-Null
      if ($LASTEXITCODE -eq 0) { Write-Log "Plano Alto desempenho ativado." 'OK' } else { Write-Log "Nao foi possivel mudar plano de energia." 'WARN' }
    }

    $afterTemp = Get-TempEstimate
    $TempValue.Text = (Format-Bytes $afterTemp)
    $TempSub.Text = "em pastas temporarias/cache"
    Update-Dashboard | Out-Null
    Write-Log "=== OTIMIZACAO COMPLETA FINALIZADA ===" 'OK'
    Write-Log "Temporarios agora: $(Format-Bytes $afterTemp)."
    Set-UiBusy $false
    Invoke-Scan
    return
  } catch {
    Write-Log "Erro na otimizacao completa: $($_.Exception.Message)" 'ERROR'
  } finally {
    Set-UiBusy $false
  }
}

# -------------------- RAM REGEDIT --------------------
function Get-RamRegProfile {
  $tag = '8'
  if ($ModeRam4.IsChecked)  { $tag = '4' }
  elseif ($ModeRam8.IsChecked)  { $tag = '8' }
  elseif ($ModeRam12.IsChecked) { $tag = '12' }
  elseif ($ModeRam16.IsChecked) { $tag = '16' }
  elseif ($ModeRam24.IsChecked) { $tag = '24' }
  elseif ($ModeRam32.IsChecked) { $tag = '32' }
  switch ($tag) {
    '4'  { return @{ Label='4 GB';   IoPage=33554432  } }
    '8'  { return @{ Label='8 GB';   IoPage=67108864  } }
    '12' { return @{ Label='12 GB';  IoPage=134217728 } }
    '16' { return @{ Label='16 GB';  IoPage=134217728 } }
    '24' { return @{ Label='24 GB';  IoPage=268435456 } }
    '32' { return @{ Label='32 GB+'; IoPage=268435456 } }
  }
}

function New-RamRegContent([hashtable]$p) {
  $io = [int]$p.IoPage
  $label = $p.Label
  $lines = @()
  $lines += 'Windows Registry Editor Version 5.00'
  $lines += ''
  $lines += "; Clock Angel PC Optimizer - Perfil RAM: $label"
  $lines += '; Gerado automaticamente. Crie um ponto de restauracao antes de aplicar (recomendado).'
  $lines += '; Ajustes seguros/reversiveis focados em responsividade de memoria.'
  $lines += ''
  $lines += '[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management]'
  $lines += '"DisablePagingExecutive"=dword:00000001'
  $lines += '"LargeSystemCache"=dword:00000000'
  $lines += ('"IoPageLockLimit"=dword:{0:x8}' -f $io)
  $lines += ''
  $lines += '[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management\PrefetchParameters]'
  $lines += '"EnablePrefetcher"=dword:00000003'
  $lines += '"EnableSuperfetch"=dword:00000003'
  $lines += ''
  $lines += '[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile]'
  $lines += '"SystemResponsiveness"=dword:0000000a'
  $lines += '"NetworkThrottlingIndex"=dword:ffffffff'
  $lines += ''
  $lines += '[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games]'
  $lines += '"GPU Priority"=dword:00000008'
  $lines += '"Priority"=dword:00000006'
  $lines += '"Scheduling Category"="High"'
  $lines += '"SFIO Priority"="High"'
  $lines += ''
  $lines += '[HKEY_CURRENT_USER\Control Panel\Desktop]'
  $lines += '"MenuShowDelay"="0"'
  $lines += '"WaitToKillAppTimeout"="5000"'
  $lines += ''
  $lines += '[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control]'
  $lines += '"WaitToKillServiceTimeout"="5000"'
  return ($lines -join "`r`n")
}

function Save-RamRegFile {
  try {
    $p = Get-RamRegProfile
    $content = New-RamRegContent $p
    $dir = Join-Path $PSScriptRoot 'reg'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $safe = ($p.Label -replace '[^0-9A-Za-z\+]', '')
    $path = Join-Path $dir ("ClockAngel-RAM-" + $safe + ".reg")
    Set-Content -LiteralPath $path -Value $content -Encoding Unicode
    $script:LastRamRegPath = $path
    Write-Log "Arquivo .reg gerado ($($p.Label)): $path" 'OK'
    Write-Log "Dica: clique com o botao direito > Mesclar (ou use 'Aplicar .reg (Admin)')." 'OK'
    $ActionHint.Text = "Arquivo .reg gerado para $($p.Label). Local: $path"
    return $path
  } catch {
    Write-Log "Erro ao gerar .reg: $($_.Exception.Message)" 'ERROR'
    return $null
  }
}

function Apply-RamRegFile {
  try {
    $path = $script:LastRamRegPath
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { $path = Save-RamRegFile }
    if (-not $path) { return }
    if (-not $script:IsAdmin) {
      Write-Log "Aplicacao do .reg requer Administrador. Gere o arquivo e mescle manualmente como Admin, ou reabra o programa como Admin." 'WARN'
      $ActionHint.Text = "Para aplicar o .reg automaticamente, execute o programa como Administrador."
      return
    }
    $confirm = [System.Windows.MessageBox]::Show(
      "Aplicar o perfil de RAM no Registro do Windows?`n`nArquivo: $path`n`nRecomendado: criar ponto de restauracao antes.",
      'Confirmar aplicacao do .reg',
      [System.Windows.MessageBoxButton]::YesNo,
      [System.Windows.MessageBoxImage]::Warning
    )
    if ($confirm -ne [System.Windows.MessageBoxResult]::Yes) {
      Write-Log "Aplicacao do .reg cancelada pelo usuario." 'WARN'
      return
    }
    $p = Start-Process -FilePath 'reg.exe' -ArgumentList @('import', "`"$path`"") -Wait -PassThru -WindowStyle Hidden
    if ($p.ExitCode -eq 0) {
      Write-Log "Perfil de RAM aplicado no Registro com sucesso. Reinicie o PC para efeito completo." 'OK'
      $ActionHint.Text = "Perfil aplicado. Reinicie o PC para concluir."
    } else {
      Write-Log "reg.exe retornou codigo $($p.ExitCode) ao importar o .reg." 'WARN'
    }
  } catch {
    Write-Log "Erro ao aplicar .reg: $($_.Exception.Message)" 'ERROR'
  }
}

function Open-RegFolder {
  try {
    $dir = Join-Path $PSScriptRoot 'reg'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Start-Process explorer.exe "`"$dir`"" | Out-Null
    Write-Log "Pasta de perfis .reg aberta." 'OK'
  } catch {
    Write-Log "Nao foi possivel abrir a pasta: $($_.Exception.Message)" 'WARN'
  }
}
# -------------------- Navigation --------------------
$script:Pages = @{
  Dashboard   = $PageDashboard
  Optimize    = $PageOptimize
  Ram         = $PageRam
  Security    = $PageSecurity
  Startup     = $PageStartup
  Performance = $PagePerformance
  Cmd         = $PageCmd
  Internet    = $PageInternet
  Drivers     = $PageDrivers
  Admin       = $PageAdmin
}
$script:NavButtons = @{
  Dashboard   = $NavDashboard
  Optimize    = $NavOptimize
  Ram         = $NavRam
  Security    = $NavSecurity
  Startup     = $NavStartup
  Performance = $NavPerformance
  Cmd         = $NavCmd
  Internet    = $NavInternet
  Drivers     = $NavDrivers
  Admin       = $NavAdmin
}
function Get-Brush([string]$Key){
  $b = $window.TryFindResource($Key)
  if($null -ne $b){ return $b }
  return [System.Windows.Media.Brushes]::Transparent
}
function Set-BrushColor([string]$Key, [string]$Hex){
  try {
    $b = $window.Resources[$Key]
    if ($null -ne $b -and $b -is [System.Windows.Media.SolidColorBrush]) {
      $b.Color = ([System.Windows.Media.ColorConverter]::ConvertFromString($Hex))
    }
  } catch {}
}
function Set-ActiveNav([string]$name) {
  $script:CurrentPage = $name
  foreach ($k in $script:Pages.Keys) {
    $script:Pages[$k].Visibility = if ($k -eq $name) { 'Visible' } else { 'Collapsed' }
  }
  foreach ($k in $script:NavButtons.Keys) {
    $btn = $script:NavButtons[$k]
    $isActive = ($k -eq $name)
    $btn.Background  = Get-Brush $(if($isActive){'NavActive'} else {'Card'})
    $btn.BorderBrush = Get-Brush $(if($isActive){'NavActiveLine'} else {'Line'})
    $btn.Foreground  = Get-Brush 'Text'
    $btn.FontWeight  = if($isActive){ 'SemiBold' } else { 'Normal' }
  }
  # animacao suave de entrada
  try {
    $p = $script:Pages[$name]
    if($p){
      $p.Opacity = 0
      $p.RenderTransform = New-Object System.Windows.Media.TranslateTransform(0,10)
      $da = New-Object System.Windows.Media.Animation.DoubleAnimation(0,1,[System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(220)))
      $da.EasingFunction = New-Object System.Windows.Media.Animation.QuadraticEase
      $dy = New-Object System.Windows.Media.Animation.DoubleAnimation(10,0,[System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(220)))
      $dy.EasingFunction = New-Object System.Windows.Media.Animation.QuadraticEase
      $p.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $da)
      ($p.RenderTransform).BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $dy)
    }
  } catch {}
  switch ($name) {
    'Dashboard'   { $PageTitle.Text='Visao geral'; $PageSubtitle.Text='Diagnostico do PC, acoes rapidas e status geral.' }
    'Optimize'    { $PageTitle.Text='Otimizar'; $PageSubtitle.Text='Modos de otimizacao, limpeza segura e ajustes de desempenho.' }
    'Ram'         { $PageTitle.Text='Regedit RAM'; $PageSubtitle.Text='Gere um .reg seguro para ajustar gerenciamento de memoria (por quantidade de RAM).' }
    'Security'    { $PageTitle.Text='Seguranca'; $PageSubtitle.Text='Status do Windows Defender e verificacao rapida.' }
    'Startup'     { $PageTitle.Text='Inicializacao'; $PageSubtitle.Text='Veja apps que iniciam com o Windows e abra as configuracoes do sistema.' }
    'Performance' { $PageTitle.Text='Desempenho+'; $PageSubtitle.Text='Nucleos, plano de boot e perfil de administrador.' }
    'Cmd'         { $PageTitle.Text='CMD / Rede'; $PageSubtitle.Text='Comandos rapidos, reparo e rede.' }
    'Internet'    { $PageTitle.Text='Internet'; $PageSubtitle.Text='Otimizar, testar e restaurar configuracoes de rede.' }
    'Drivers'     { $PageTitle.Text='Drivers / GPU'; $PageSubtitle.Text='Detecte sua placa de video e abra o site oficial para atualizar. Atualize todos os drivers e, se precisar ativar o Windows, procure uma chave no YouTube (geralmente funciona).'; try{ Update-GpuInfoUi } catch{} }
    'Admin'       { $PageTitle.Text='Modo Admin'; $PageSubtitle.Text='Painel interno protegido por senha (prompt e descricao tecnica).' }
  }
}
# micro-animacao nos botoes de nav
foreach($nb in @($NavDashboard,$NavOptimize,$NavRam,$NavSecurity,$NavStartup,$NavPerformance,$NavCmd,$NavInternet,$NavDrivers,$NavAdmin)){
  if($null -eq $nb){ continue }
  try {
    $nb.RenderTransformOrigin = [System.Windows.Point]::new(0.5,0.5)
    $nb.RenderTransform = New-Object System.Windows.Media.ScaleTransform(1,1)
    $nb.Add_MouseEnter({
      try {
        $da = New-Object System.Windows.Media.Animation.DoubleAnimation(1.02,[System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(120)))
        ($this.RenderTransform).BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $da)
        ($this.RenderTransform).BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $da)
      } catch {}
    })
    $nb.Add_MouseLeave({
      try {
        $da = New-Object System.Windows.Media.Animation.DoubleAnimation(1.0,[System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(120)))
        ($this.RenderTransform).BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $da)
        ($this.RenderTransform).BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $da)
      } catch {}
    })
  } catch {}
}

$NavDashboard.Add_Click({ Set-ActiveNav 'Dashboard' })
$NavOptimize.Add_Click({ Set-ActiveNav 'Optimize' })
$NavRam.Add_Click({ Set-ActiveNav 'Ram' })
$NavSecurity.Add_Click({ Set-ActiveNav 'Security' })
$NavStartup.Add_Click({ Set-ActiveNav 'Startup' })
$NavPerformance.Add_Click({ Set-ActiveNav 'Performance' })
$NavCmd.Add_Click({ Set-ActiveNav 'Cmd' })
$NavInternet.Add_Click({ Set-ActiveNav 'Internet' })
  $NavDrivers.Add_Click({ Set-ActiveNav 'Drivers' })
$NavAdmin.Add_Click({ Set-ActiveNav 'Admin' })

# -------------------- Core helpers --------------------
function Get-SystemInfoText {
  try {
    $os = Get-CimInstance Win32_OperatingSystem
    $cs = Get-CimInstance Win32_ComputerSystem
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $uptime = (Get-Date) - $os.LastBootUpTime
    $uptimeStr = '{0}d {1}h {2}m' -f $uptime.Days, $uptime.Hours, $uptime.Minutes
    $totalRam = [double]$cs.TotalPhysicalMemory
    $freeRam = [double]$os.FreePhysicalMemory * 1KB
    $usedRam = $totalRam - $freeRam
    $disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'" | Select-Object -First 1
    $lines = @()
    $lines += "Computador: $($cs.Name)"
    $lines += "Usuario: $($env:USERNAME)"
    $lines += "Sistema: $($os.Caption) ($($os.Version))"
    $lines += "CPU: $($cpu.Name)"
    $lines += "RAM: $(Format-Bytes $usedRam) / $(Format-Bytes $totalRam) em uso"
    if ($disk) {
      $lines += "Disco C:: $(Format-Bytes ([double]$disk.FreeSpace)) livres de $(Format-Bytes ([double]$disk.Size))"
    }
    $lines += "Uptime: $uptimeStr"
    $lines += "Administrador: $(if ($script:IsAdmin) { 'Sim' } else { 'Nao (algumas acoes limitadas)' })"
    return ($lines -join [Environment]::NewLine)
  } catch {
    return "Nao foi possivel ler informacoes do sistema: $($_.Exception.Message)"
  }
}

function Update-Dashboard {
  try {
    $os = Get-CimInstance Win32_OperatingSystem
    $cs = Get-CimInstance Win32_ComputerSystem
    $totalRam = [double]$cs.TotalPhysicalMemory
    $freeRam = [double]$os.FreePhysicalMemory * 1KB
    $usedRam = $totalRam - $freeRam
    $ramPct = if ($totalRam -gt 0) { [math]::Round(($usedRam / $totalRam) * 100) } else { 0 }

    $cpuPct = 0
    try {
      $cpuPct = (Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average
      if ($null -eq $cpuPct) { $cpuPct = 0 }
      $cpuPct = [math]::Round([double]$cpuPct)
    } catch { $cpuPct = 0 }

    $disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'" | Select-Object -First 1
    $diskFree = [double]$disk.FreeSpace
    $diskTotal = [double]$disk.Size
    $diskPctFree = if ($diskTotal -gt 0) { [math]::Round(($diskFree / $diskTotal) * 100) } else { 0 }

    $CpuValue.Text = "$cpuPct%"
    $CpuSub.Text = "uso atual"
    $RamValue.Text = "$ramPct%"
    $RamSub.Text = "$(Format-Bytes $usedRam) de $(Format-Bytes $totalRam)"
    $DiskValue.Text = "$diskPctFree%"
    $DiskSub.Text = "$(Format-Bytes $diskFree) livres"
    try {
      if($GpuValue){
        $g = Get-GpuInfo
        if($g -and $g.Name){
          $GpuValue.Text = [string]$g.Short
          $GpuValue.ToolTip = [string]$g.Name
          $GpuValue.Foreground = (Get-Brush 'Text')
          $script:LastDetectedGpu = [string]$g.Name
          if($GpuSub){ $GpuSub.Text = 'clique em "Drivers / GPU" para atualizar' }
        } else {
          $GpuValue.Text = 'Nao detectada'
          $GpuValue.Foreground = (Get-Brush 'Warn')
          $GpuValue.ToolTip = 'GPU nao detectada (tente abrir como Administrador)'
          if($GpuSub){ $GpuSub.Text = 'abra a aba Drivers / GPU' }
        }
      }
    } catch {
      if($GpuValue -and ($GpuValue.Text -eq 'Detectando...' -or $GpuValue.Text -eq '--' -or [string]::IsNullOrWhiteSpace($GpuValue.Text))){
        $GpuValue.Text = 'Nao detectada'
        $GpuValue.Foreground = (Get-Brush 'Warn')
      }
    }
    $SysInfo.Text = Get-SystemInfoText

    # pontuacao rapida (tempo real) para o dashboard nao ficar vazio
    try {
      $qScore = 100
      if ($ramPct -ge 90) { $qScore -= 25 } elseif ($ramPct -ge 80) { $qScore -= 12 } elseif ($ramPct -ge 70) { $qScore -= 5 }
      if ($diskPctFree -le 5) { $qScore -= 25 } elseif ($diskPctFree -le 10) { $qScore -= 18 } elseif ($diskPctFree -le 20) { $qScore -= 8 }
      if ($cpuPct -ge 90) { $qScore -= 10 } elseif ($cpuPct -ge 80) { $qScore -= 5 }
      $tempQuick = 0.0
      try { $tempQuick = [double](Get-TempEstimate) } catch { $tempQuick = 0.0 }
      if ($tempQuick -gt 5GB) { $qScore -= 12 } elseif ($tempQuick -gt 2GB) { $qScore -= 8 } elseif ($tempQuick -gt 500MB) { $qScore -= 4 }
      if ($qScore -lt 0) { $qScore = 0 }; if ($qScore -gt 100) { $qScore = 100 }
      # so atualiza score rapido se ainda nao houve scan completo
      $hasScan = $false
      try { $hasScan = ($null -ne $script:LastScanScore -and $ScoreValue.Text -ne '--' -and $ScoreValue.Text -ne '') } catch { $hasScan = $false }
      if(-not $hasScan){
        $ScoreValue.Text = "$qScore"
        $ScoreBar.Value = [double]$qScore
        $qLabel = if ($qScore -ge 85) { "Otimo. PC em boa forma." } elseif ($qScore -ge 70) { "Bom, mas pode melhorar." } elseif ($qScore -ge 50) { "Regular. Recomendado otimizar." } else { "Atencao. Vale otimizar agora." }
        $ScoreLabel.Text = $qLabel + " (estimativa rapida)"
        $ScoreLabel.Foreground = (Get-Brush 'Text')
        if($SideScore){ $SideScore.Text = "$qScore" }
        if($SideScoreLabel){
          $short = if ($qScore -ge 85) { "Otimo" } elseif ($qScore -ge 70) { "Bom" } elseif ($qScore -ge 50) { "Regular" } else { "Atencao" }
          $SideScoreLabel.Text = "$short / 100"
          $SideScoreLabel.Foreground = (Get-Brush 'Text')
          $SideScoreLabel.ToolTip = $qLabel
        }
      }
    } catch {}

    return @{ Cpu=$cpuPct; Ram=$ramPct; DiskFreePct=$diskPctFree }
  } catch {
    Write-Log "Falha ao atualizar painel: $($_.Exception.Message)" 'WARN'
    return @{ Cpu=0; Ram=0; DiskFreePct=0 }
  }
}

function Get-TempEstimate {
  $total = 0.0
  foreach ($t in (Get-TempTargets)) {
    if ($t.Name -eq 'Cache de miniaturas (Explorer)') {
      try {
        $explorer = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Explorer'
        if (Test-Path -LiteralPath $explorer) {
          $items = Get-ChildItem -LiteralPath $explorer -Force -ErrorAction SilentlyContinue -Filter 'thumbcache_*.db'
          foreach ($it in $items) { if (-not $it.PSIsContainer) { $total += [double]$it.Length } }
        }
      } catch { }
    } else {
      $total += Get-FolderSize $t.Path
    }
  }
  return $total
}

function Get-DefenderStatusSafe {
  $result = [PSCustomObject]@{ Available=$false; RealTime=$false; SignatureAgeDays=999; Raw=$null }
  try {
    $job = Start-Job -ScriptBlock {
      try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        [pscustomobject]@{
          Ok = $true
          RealTime = [bool]$mp.RealTimeProtectionEnabled
          SigDays = [int]((Get-Date) - $mp.AntivirusSignatureLastUpdated).Days
        }
      } catch { [pscustomobject]@{ Ok=$false; RealTime=$false; SigDays=999 } }
    }
    $done = Wait-Job -Job $job -Timeout 3
    if ($done) {
      $mp = Receive-Job -Job $job -ErrorAction SilentlyContinue | Select-Object -First 1
      if ($mp -and $mp.Ok) {
        $result.Available = $true
        $result.RealTime = [bool]$mp.RealTime
        $result.SignatureAgeDays = [int]$mp.SigDays
      }
    }
    Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
  } catch { }
  return $result
}

function Invoke-Scan {
  Set-UiBusy $true
  try {
    Write-Log "Iniciando analise do PC..."
    $ActionHint.Text = "Analisando sistema..."
    Invoke-UiPump
    $metrics = Update-Dashboard
    if(-not $metrics){ $metrics = @{ Cpu=0; Ram=0; DiskFreePct=0 } }
    Invoke-UiPump
    $ActionHint.Text = "Calculando temporarios..."
    $tempBytes = 0.0
    try { $tempBytes = [double](Get-TempEstimate) } catch { $tempBytes = 0.0 }
    $TempValue.Text = (Format-Bytes $tempBytes)
    $TempSub.Text = "em pastas temporarias/cache"
    Invoke-UiPump

    $score = 100
    $notes = @()
    $ramN = [int]$metrics.Ram
    $diskFreeN = [int]$metrics.DiskFreePct
    if ($ramN -ge 90) { $score -= 25; $notes += "RAM muito alta" }
    elseif ($ramN -ge 80) { $score -= 15; $notes += "RAM alta" }
    elseif ($ramN -ge 70) { $score -= 7 }

    if ($diskFreeN -le 10) { $score -= 25; $notes += "Pouco espaco em disco" }
    elseif ($diskFreeN -le 20) { $score -= 12; $notes += "Espaco em disco baixo" }

    if ($tempBytes -gt 2GB) { $score -= 20; $notes += "Muitos temporarios" }
    elseif ($tempBytes -gt 500MB) { $score -= 10; $notes += "Temporarios acumulados" }
    elseif ($tempBytes -gt 100MB) { $score -= 4 }

    $ActionHint.Text = "Verificando seguranca..."
    Invoke-UiPump
    try {
      $defStatus = Get-DefenderStatusSafe
      if ($defStatus -and $defStatus.Available) {
        if (-not $defStatus.RealTime) { $score -= 20; $notes += "Protecao em tempo real desativada" }
        if ($defStatus.SignatureAgeDays -gt 7) { $score -= 10; $notes += "Assinaturas do Defender desatualizadas" }
        Write-Log "Defender: tempo real=$(if($defStatus.RealTime){'ON'}else{'OFF'}), assinaturas=$($defStatus.SignatureAgeDays) dia(s)."
      } else {
        Write-Log "Defender: status nao disponivel neste sistema." 'WARN'
      }
    } catch {
      Write-Log "Defender: nao foi possivel verificar agora." 'WARN'
    }

    if ($score -lt 0) { $score = 0 }
    if ($score -gt 100) { $score = 100 }
    $ScoreValue.Text = "$score"
    $ScoreBar.Value = [double]$score
    $label = if ($score -ge 85) { "Otimo. PC em boa forma." }
             elseif ($score -ge 70) { "Bom, mas pode melhorar." }
             elseif ($score -ge 50) { "Regular. Recomendado otimizar." }
             else { "Atencao. Limpeza/ajustes recomendados." }
    if ($notes.Count -gt 0) { $label += " (" + ($notes -join ', ') + ")" }
    $ScoreLabel.Text = $label
    try {
      if($SideScore){ $SideScore.Text = "$score" }
      if($SideScoreLabel){
        $short = if ($score -ge 85) { "Otimo" } elseif ($score -ge 70) { "Bom" } elseif ($score -ge 50) { "Regular" } else { "Atencao" }
        $SideScoreLabel.Text = "$short / 100"
        $SideScoreLabel.ToolTip = $label
      }
    } catch {}
    $script:LastScanScore = $score
    Write-Log "Analise concluida. Pontuacao: $score/100." 'OK'
  } catch {
    Write-Log "Erro na analise: $($_.Exception.Message)" 'ERROR'
    try {
      $ScoreValue.Text = "--"
      $ScoreLabel.Text = "Falha na analise. Tente novamente."
      if($SideScoreLabel){ $SideScoreLabel.Text = "Falha na analise" }
    } catch {}
  } finally {
    Set-UiBusy $false
  }
}

function Invoke-CleanTemp {
  Set-UiBusy $true
  try {
    $targets = Get-TempTargets | Where-Object { $_.Enabled }
    if (-not $targets -or $targets.Count -eq 0) {
      Write-Log "Nenhum item de limpeza temporaria selecionado." 'WARN'
      return
    }
    $totalRemoved = 0
    $totalFreed = 0.0
    foreach ($t in $targets) {
      if ($t.Name -eq 'Prefetch' -and -not $script:IsAdmin) {
        Write-Log "Prefetch ignorado (requer Administrador)." 'WARN'
        continue
      }
      if (-not (Test-Path -LiteralPath $t.Path)) {
        Write-Log "$($t.Name): pasta nao encontrada, ignorando."
        continue
      }
      Write-Log "Limpando: $($t.Name) ..."
      $pattern = if ($t.Pattern) { $t.Pattern } else { '*' }
      $r = Clear-FolderContents -Path $t.Path -Pattern $pattern
      $totalRemoved += [int]$r.Removed
      $totalFreed += [double]$r.Freed
      Write-Log "$($t.Name): $($r.Removed) itens removidos, $(Format-Bytes $r.Freed) liberados." 'OK'
    }
    if ($ChkThumbs.IsChecked) {
      $explorer = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Explorer'
      if (Test-Path -LiteralPath $explorer) {
        $r2 = Clear-FolderContents -Path $explorer -Pattern 'iconcache_*.db'
        if ($r2.Removed -gt 0) {
          $totalRemoved += [int]$r2.Removed
          $totalFreed += [double]$r2.Freed
          Write-Log "Icon cache: $($r2.Removed) itens removidos, $(Format-Bytes $r2.Freed) liberados." 'OK'
        }
      }
    }
    Write-Log "Limpeza de temporarios concluida. Total: $totalRemoved itens, $(Format-Bytes $totalFreed) liberados." 'OK'
    $TempValue.Text = (Format-Bytes (Get-TempEstimate))
    $TempSub.Text = "em pastas temporarias/cache"
    Update-Dashboard | Out-Null
  } catch {
    Write-Log "Erro na limpeza de temporarios: $($_.Exception.Message)" 'ERROR'
  } finally {
    Set-UiBusy $false
  }
}

function Invoke-EmptyRecycleBin {
  Set-UiBusy $true
  try {
    Write-Log "Esvaziando Lixeira..."
    Clear-RecycleBin -Force -ErrorAction Stop
    Write-Log "Lixeira esvaziada." 'OK'
  } catch {
    $msg = $_.Exception.Message
    if ($msg -match 'Cannot find path' -or $msg -match 'element not found' -or $msg -match 'no est') {
      Write-Log "Lixeira ja estava vazia ou nao ha itens para remover." 'OK'
    } else {
      Write-Log "Nao foi possivel esvaziar a Lixeira: $msg" 'WARN'
    }
  } finally {
    Set-UiBusy $false
  }
}

function Invoke-FlushDns {
  Set-UiBusy $true
  try {
    Write-Log "Limpando cache DNS..."
    $out = ipconfig /flushdns 2>&1 | Out-String
    if ($LASTEXITCODE -eq 0) { Write-Log "Cache DNS limpo com sucesso." 'OK' }
    else { Write-Log "ipconfig retornou codigo $LASTEXITCODE. $out" 'WARN' }
  } catch {
    Write-Log "Erro ao limpar DNS: $($_.Exception.Message)" 'ERROR'
  } finally {
    Set-UiBusy $false
  }
}

function Invoke-PowerPlan {
  Set-UiBusy $true
  try {
    Write-Log "Aplicando plano de energia Alto desempenho..."
    $high = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
    $out = powercfg /setactive $high 2>&1 | Out-String
    if ($LASTEXITCODE -eq 0) {
      Write-Log "Plano de energia Alto desempenho ativado." 'OK'
    } else {
      $ultimate = 'e9a42b02-d5df-448d-aa00-03f14749eb61'
      $out2 = powercfg /setactive $ultimate 2>&1 | Out-String
      if ($LASTEXITCODE -eq 0) { Write-Log "Plano de energia Desempenho Maximo ativado." 'OK' }
      else { Write-Log "Nao foi possivel alterar o plano de energia. $out" 'WARN' }
    }
  } catch {
    Write-Log "Erro ao ajustar plano de energia: $($_.Exception.Message)" 'ERROR'
  } finally {
    Set-UiBusy $false
  }
}

function Invoke-StartupInfo {
  Set-UiBusy $true
  try {
    Write-Log "Verificando itens de inicializacao..."
    $items = @()
    $runKeys = @(
      'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
      'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run'
    )
    foreach ($k in $runKeys) {
      if (Test-Path $k) {
        $props = Get-ItemProperty -Path $k -ErrorAction SilentlyContinue
        if ($props) {
          $props.PSObject.Properties | Where-Object { $_.Name -notin @('PSPath','PSParentPath','PSChildName','PSDrive','PSProvider') } | ForEach-Object {
            $items += [PSCustomObject]@{ Nome=$_.Name; Origem=$k }
          }
        }
      }
    }
    $startupFolder = [Environment]::GetFolderPath('Startup')
    if (Test-Path $startupFolder) {
      Get-ChildItem -LiteralPath $startupFolder -Force -ErrorAction SilentlyContinue | ForEach-Object {
        $items += [PSCustomObject]@{ Nome=$_.Name; Origem='Pasta Inicializar (Usuario)' }
      }
    }
    if ($items.Count -eq 0) {
      Write-Log "Nenhum item de inicializacao encontrado nos locais comuns." 'OK'
    } else {
      Write-Log "Itens de inicializacao encontrados: $($items.Count)."
      foreach ($it in $items | Select-Object -First 20) { Write-Log "  - $($it.Nome) [$($it.Origem)]" }
      if ($items.Count -gt 20) { Write-Log "  ... e mais $($items.Count - 20) item(ns)." }
      Write-Log "Dica: desative itens desnecessarios em Configuracoes > Apps > Inicializacao." 'WARN'
    }
  } catch {
    Write-Log "Erro ao verificar inicializacao: $($_.Exception.Message)" 'ERROR'
  } finally {
    Set-UiBusy $false
  }
}

function Invoke-DefenderStatus {
  Set-UiBusy $true
  try {
    Write-Log "Verificando seguranca (Microsoft Defender)..."
    $ActionHint.Text = "Consultando Microsoft Defender..."
    Invoke-UiPump
    $mp = $null
    try {
      $job = Start-Job -ScriptBlock {
        try { Get-MpComputerStatus -ErrorAction Stop | Select-Object RealTimeProtectionEnabled,AntivirusEnabled,AntispywareEnabled,AntivirusSignatureLastUpdated,QuickScanEndTime,FullScanEndTime } catch { $null }
      }
      $done = Wait-Job -Job $job -Timeout 4
      if ($done) { $mp = Receive-Job -Job $job -ErrorAction SilentlyContinue | Select-Object -First 1 }
      Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
    } catch { $mp = $null }
    if (-not $mp) {
      Write-Log "Microsoft Defender nao esta disponivel/consultavel neste sistema." 'WARN'
      Write-Log "Abra a Seguranca do Windows para verificar protecao." 'WARN'
      if ($SecurityStatusText) { $SecurityStatusText.Text = "Status: Defender indisponivel/nao consultavel. Abra a Seguranca do Windows." }
      return
    }
    $rt = if ($mp.RealTimeProtectionEnabled) { 'ATIVA' } else { 'DESATIVADA' }
    $av = if ($mp.AntivirusEnabled) { 'ATIVO' } else { 'DESATIVADO' }
    $as = if ($mp.AntispywareEnabled) { 'ATIVO' } else { 'DESATIVADO' }
    $age = 999
    try { $age = [int]((Get-Date) - $mp.AntivirusSignatureLastUpdated).Days } catch { $age = 999 }
    $lastQuick = if ($mp.QuickScanEndTime) { $mp.QuickScanEndTime.ToString('dd/MM/yyyy HH:mm') } else { 'nunca/indisponivel' }
    $lastFull = if ($mp.FullScanEndTime) { $mp.FullScanEndTime.ToString('dd/MM/yyyy HH:mm') } else { 'nunca/indisponivel' }
    Write-Log "Defender Antivirus: $av | Antispyware: $as | Protecao em tempo real: $rt"
    Write-Log "Idade das assinaturas: $age dia(s) | Ultimo scan rapido: $lastQuick | Ultimo scan completo: $lastFull"
    if (-not $mp.RealTimeProtectionEnabled) { Write-Log "ALERTA: protecao em tempo real desativada. Ative na Seguranca do Windows." 'WARN' }
    else { Write-Log "Protecao em tempo real ativa." 'OK' }
    if ($age -gt 7) { Write-Log "Assinaturas antigas. Execute Windows Update / Atualizacao de protecao." 'WARN' }
    else { Write-Log "Assinaturas atualizadas." 'OK' }
    if ($SecurityStatusText) { $SecurityStatusText.Text = "Status: AV $av | Tempo real $rt | Assinaturas: $age dia(s)" }
  } catch {
    Write-Log "Erro ao verificar Defender: $($_.Exception.Message)" 'ERROR'
  } finally {
    Set-UiBusy $false
  }
}

function Invoke-DefenderQuickScan {
  Set-UiBusy $true
  try {
    Write-Log "Iniciando verificacao rapida (Microsoft Defender)..."
    $st = Get-DefenderStatusSafe
    if (-not $st.Available) {
      Write-Log "Defender nao disponivel para scan via PowerShell neste sistema." 'WARN'
      return
    }
    Write-Log "Scan rapido iniciado em segundo plano. Acompanhe na Seguranca do Windows."
    if ($SecurityStatusText) { $SecurityStatusText.Text = "Status: scan rapido iniciado em segundo plano..." }
    $job = Start-Job -ScriptBlock { try { Start-MpScan -ScanType QuickScan -ErrorAction Stop; 'OK' } catch { $_.Exception.Message } }
    # nao bloqueia a UI; polling leve
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromSeconds(3)
    $script:ScanJob = $job
    $script:ScanTimer = $timer
    $timer.Add_Tick({
      try {
        $j = $script:ScanJob
        if ($null -eq $j) { $script:ScanTimer.Stop(); return }
        $state = $j.State
        if ($state -in @('Completed','Failed','Stopped')) {
          $res = Receive-Job -Job $j -ErrorAction SilentlyContinue | Select-Object -First 1
          Remove-Job -Job $j -Force -ErrorAction SilentlyContinue
          $script:ScanJob = $null
          $script:ScanTimer.Stop()
          if ($state -eq 'Completed' -and $res -eq 'OK') {
            Write-Log "Scan rapido concluido. Verifique o historico na Seguranca do Windows para detalhes." 'OK'
            if ($SecurityStatusText) { $SecurityStatusText.Text = "Status: scan rapido concluido." }
          } else {
            Write-Log "Scan rapido finalizou com estado $state. $res" 'WARN'
            if ($SecurityStatusText) { $SecurityStatusText.Text = "Status: scan finalizado ($state)." }
          }
          Set-UiBusy $false
        }
      } catch { try { $script:ScanTimer.Stop() } catch {}; Set-UiBusy $false }
    })
    $timer.Start()
    return
  } catch {
    Write-Log "Nao foi possivel iniciar o scan rapido: $($_.Exception.Message)" 'WARN'
    Write-Log "Tente executar como Administrador ou abrir a Seguranca do Windows." 'WARN'
  }
  Set-UiBusy $false
}
# -------------------- Mode system --------------------
function Get-ModeName {
  if ($ModeBasic.IsChecked) { return 'basico' }
  if ($ModeGamer.IsChecked) { return 'gamer' }
  if ($ModeWork.IsChecked)  { return 'trabalho' }
  return 'completo'
}

function Apply-ModeUi {
  $mode = Get-ModeName
  switch ($mode) {
    'basico' {
      $ModeHint.Text = "Modo Basico: limpeza segura (temp + DNS + lixeira). Ideal para manutencao rapida."
      $ChkUserTemp.IsChecked=$true; $ChkWinTemp.IsChecked=$false; $ChkPrefetch.IsChecked=$false; $ChkThumbs.IsChecked=$true
      $ChkRecycle.IsChecked=$true; $ChkDns.IsChecked=$true; $ChkWUCache.IsChecked=$false; $ChkPower.IsChecked=$false
    }
    'gamer' {
      $ModeHint.Text = "Modo Gamer: prioriza desempenho (plano de energia, limpeza, DNS, RAM/regedit). Bom antes de jogar."
      $ChkUserTemp.IsChecked=$true; $ChkWinTemp.IsChecked=$true; $ChkPrefetch.IsChecked=$true; $ChkThumbs.IsChecked=$true
      $ChkRecycle.IsChecked=$true; $ChkDns.IsChecked=$true; $ChkWUCache.IsChecked=$false; $ChkPower.IsChecked=$true
    }
    'trabalho' {
      $ModeHint.Text = "Modo Trabalho: estabilidade + seguranca (Defender, limpeza leve, DNS). Bom para o dia a dia."
      $ChkUserTemp.IsChecked=$true; $ChkWinTemp.IsChecked=$false; $ChkPrefetch.IsChecked=$false; $ChkThumbs.IsChecked=$true
      $ChkRecycle.IsChecked=$false; $ChkDns.IsChecked=$true; $ChkWUCache.IsChecked=$false; $ChkPower.IsChecked=$false
    }
    default {
      $ModeHint.Text = "Modo Completo: executa o pacote seguro completo (limpeza, rede, energia, seguranca)."
      $ChkUserTemp.IsChecked=$true; $ChkWinTemp.IsChecked=$true; $ChkPrefetch.IsChecked=$false; $ChkThumbs.IsChecked=$true
      $ChkRecycle.IsChecked=$true; $ChkDns.IsChecked=$true; $ChkWUCache.IsChecked=$false; $ChkPower.IsChecked=$true
    }
  }
  Write-Log "Modo selecionado: $mode." 'INFO'
}

# -------------------- Admin mode --------------------
$script:AdminUnlocked = $false
function Set-AdminUnlocked([bool]$on) {
  $script:AdminUnlocked = $on
  $AdminContent.Visibility = if ($on) { 'Visible' } else { 'Collapsed' }
  $AdminGateStatus.Text = if ($on) { "Admin ATIVO (desbloqueado nesta sessao)" } else { "Admin bloqueado" }
  $AdminGateStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString($(if($on){'#8FF0C6'}else{'#FFCC7A'}))
  if ($on) {
    $AdminPromptBox.Text = Get-ProgramPromptText
    $AdminWhatBox.Text = Get-ProgramWhatText
    Write-Log "Modo Admin desbloqueado." 'OK'
  } else {
    Write-Log "Modo Admin bloqueado." 'INFO'
  }
}

function Get-ProgramPromptText {
  $t = @()
  $t += 'Voce e o Clock Angel PC Optimizer (programa local em PowerShell/WPF).'
  $t += 'Objetivo: otimizar, limpar temporarios com seguranca, melhorar desempenho e verificar seguranca do PC Windows.'
  $t += ''
  $t += 'Regras:'
  $t += '- Nunca apagar arquivos pessoais; limpar apenas caches/temporarios conhecidos.'
  $t += '- Usar ferramentas nativas do Windows (ipconfig, powercfg, Defender, Configuracoes).'
  $t += '- Mostrar log claro do que foi feito e erros sem travar.'
  $t += '- Oferecer modos (Basico/Gamer/Trabalho/Completo) e perfis de RAM via .reg reversivel.'
  $t += '- Modo Admin protegido por senha local (1301) para exibir prompt interno e detalhes tecnicos.'
  return ($t -join [Environment]::NewLine)
}

function Get-ProgramWhatText {
  $t = @()
  $t += 'O QUE O PROGRAMA FAZ:'
  $t += '- Diagnostico: CPU, RAM, disco, uptime, inicializacao, status do Defender.'
  $t += '- Limpeza segura: TEMP do usuario, TEMP do Windows, cache de miniaturas, Prefetch (admin), cache Windows Update (admin), Lixeira.'
  $t += '- Rede: flush DNS.'
  $t += '- Desempenho: plano de energia Alto desempenho; perfis .reg por quantidade de RAM (4/8/12/16/24/32+ GB) com ajustes de memoria/responsividade.'
  $t += '- Seguranca: verifica Defender (tempo real/assinaturas) e executa verificacao rapida.'
  $t += '- Modos: Basico, Gamer, Trabalho, Completo (predefinem acoes).'
  $t += '- Admin (senha 1301): mostra prompt interno e este resumo tecnico.'
  $t += ''
  $t += 'LIMITES HONESTOS:'
  $t += '- Nao instala drivers automaticamente (abre Windows Update/Seguranca para voce).'
  $t += '- Nao remove malware por conta propria; usa Defender e acoes seguras locais.'
  $t += '- Alteracoes de Registro sao opcionais e reversiveis (arquivo .reg gerado).'
  return ($t -join [Environment]::NewLine)
}


# -------------------- CPU cores / boot --------------------
function Get-CpuCoreInfo {
  $logical = [Environment]::ProcessorCount
  $cores = $null; $sockets = $null; $name = $null
  try {
    $cpu = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1 Name,NumberOfCores,NumberOfLogicalProcessors,SocketDesignation
    if ($cpu) { $cores = $cpu.NumberOfCores; $sockets = 1; $name = ($cpu.Name -replace '\s+',' ').Trim() }
    $all = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue
    if ($all) { $sockets = @($all).Count }
  } catch { }
  return [pscustomobject]@{ Logical=$logical; Cores=$cores; Sockets=$sockets; Name=$name }
}

function Get-BootNumProc {
  try {
    $out = (bcdedit /enum "{current}" 2>&1 | Out-String)
    if ($out -match '(?im)^\s*numproc\s+([0-9]+)\s*$') { return [int]$Matches[1] }
  } catch { }
  return $null
}

function Show-CoresStatus {
  $info = Get-CpuCoreInfo
  $boot = Get-BootNumProc
  $bootText = if ($null -eq $boot) { 'sem limite (padrao = todos os nucleos)' } else { "LIMITADO a $boot (nao recomendado)" }
  $coreText = if ($info.Cores) { "$($info.Cores) nucleos fisicos / $($info.Logical) logicos" } else { "$($info.Logical) processadores logicos" }
  $nameText = if ($info.Name) { $info.Name } else { 'CPU' }
  $info = "$nameText`n$coreText`nBoot (bcdedit numproc): $bootText"
  if($CoresInfo){ $CoresInfo.Text = $info }
  if($CoreCountLabel){ $CoreCountLabel.Text = $coreText }
  if($CorePlanStatus){ $CorePlanStatus.Text = "Detectado. Ajuste so via msconfig/boot avancado se necessario." }
  Write-Log "CPU: $nameText | $coreText | boot numproc: $bootText" 'OK'
}

function Enable-AllCoresBoot {
  if (-not $script:IsAdmin) { Write-Log "Ativar nucleos no boot requer Administrador. Reabra como Admin." 'WARN'; $ActionHint.Text='Reabra como Administrador para alterar o boot.'; return }
  try {
    $before = Get-BootNumProc
    $out = (bcdedit /deletevalue "{current}" numproc 2>&1 | Out-String)
    $after = Get-BootNumProc
    if ($null -eq $after) {
      if ($null -ne $before) { Write-Log "Limite de nucleos removido do boot (antes: $before). Reinicie o PC." 'OK' }
      else { Write-Log "Nenhum limite de nucleos estava definido (ja usa todos). Nada a fazer." 'OK' }
      $ActionHint.Text = "Boot sem limite de nucleos. Reinicie o PC se houve alteracao."
    } else {
      Write-Log "Nao foi possivel remover numproc. Saida: $($out.Trim())" 'WARN'
    }
    Show-CoresStatus
  } catch { Write-Log "Erro ao ativar nucleos: $($_.Exception.Message)" 'ERROR' }
}

function Reset-CoresBootDefault {
  Enable-AllCoresBoot
}

# -------------------- Windows account admin --------------------
function Get-LocalAdminGroupName {
  try {
    $sid = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')
    $acct = $sid.Translate([System.Security.Principal.NTAccount]).Value
    return ($acct.Split('\')[-1])
  } catch { return 'Administradores' }
}

function Test-CurrentUserAdminMember {
  $user = "$env:USERDOMAIN\$env:USERNAME"
  $group = Get-LocalAdminGroupName
  try {
    $members = Get-LocalGroupMember -Group $group -ErrorAction Stop | ForEach-Object { $_.Name }
    return ($members -contains $user) -or ($members -contains $env:USERNAME)
  } catch {
    try {
      $out = (net localgroup "$group" 2>&1 | Out-String)
      return $out.ToLower().Contains($env:USERNAME.ToLower())
    } catch { return $null }
  }
}

function Show-AdminAccountStatus {
  $group = Get-LocalAdminGroupName
  $is = Test-CurrentUserAdminMember
  $state = if ($is -eq $true) { 'SIM (ja e admin local)' } elseif ($is -eq $false) { 'NAO (conta padrao)' } else { 'desconhecido' }
  $AdminAccountInfo.Text = "Conta: $env:USERDOMAIN\$env:USERNAME`nGrupo admin local: $group`nMembro admin: $state"
  Write-Log "Conta atual: $env:USERNAME | Admin local: $state" 'INFO'
}

function Make-CurrentUserAdmin {
  if (-not $script:IsAdmin) { Write-Log "Para tornar a conta admin, execute este programa como Administrador." 'WARN'; $ActionHint.Text='Reabra como Administrador para alterar a conta.'; return }
  $user = "$env:USERDOMAIN\$env:USERNAME"
  $group = Get-LocalAdminGroupName
  $confirm = [System.Windows.MessageBox]::Show("Adicionar '$user' ao grupo local '$group' (Administradores)?`n`nFaca logoff/login depois para aplicar.","Confirmar",[System.Windows.MessageBoxButton]::YesNo,[System.Windows.MessageBoxImage]::Warning)
  if ($confirm -ne [System.Windows.MessageBoxResult]::Yes) { Write-Log "Operacao cancelada." 'WARN'; return }
  try {
    Add-LocalGroupMember -Group $group -Member $user -ErrorAction Stop
    Write-Log "Conta '$user' adicionada ao grupo '$group'. Faca logoff/login para aplicar." 'OK'
  } catch {
    try {
      $out = (net localgroup "$group" "$user" /add 2>&1 | Out-String)
      if ($LASTEXITCODE -eq 0) { Write-Log "Conta '$user' adicionada ao grupo '$group' (net). Faca logoff/login." 'OK' }
      else { Write-Log "Falha ao adicionar: $($out.Trim())" 'WARN' }
    } catch { Write-Log "Erro ao tornar admin: $($_.Exception.Message)" 'ERROR' }
  }
  Show-AdminAccountStatus
}

# -------------------- CMD runner + Internet optimize --------------------
function Invoke-CmdLogged([string]$label, [string]$file, [string]$args, [bool]$requireAdmin=$false) {
  if ($requireAdmin -and -not $script:IsAdmin) { Write-Log "$label requer Administrador." 'WARN'; return }
  Set-UiBusy $true
  try {
    Write-Log "Executando: $label ..."
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $file
    $psi.Arguments = $args
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $proc = [System.Diagnostics.Process]::Start($psi)
    $stdout = $proc.StandardOutput.ReadToEnd()
    $stderr = $proc.StandardError.ReadToEnd()
    $proc.WaitForExit()
    $code = $proc.ExitCode
    $out = (($stdout + "`n" + $stderr).Trim())
    if ($out.Length -gt 1200) { $out = $out.Substring(0,1200) + "..." }
    if ($code -eq 0) { Write-Log "$label concluido (exit 0)." 'OK' } else { Write-Log "$label finalizou (exit $code)." 'WARN' }
    if ($out) { foreach($ln in ($out -split "(`r?`n)")) { if($ln.Trim()){ Write-Log ("  " + $ln.Trim()) } } }
  } catch {
    Write-Log "Erro em ${label}: $($_.Exception.Message)" 'ERROR'
  } finally { Set-UiBusy $false }
}

function Optimize-Internet {
  Set-UiBusy $true
  try {
    Write-Log "=== OTIMIZACAO DE INTERNET (segura) ==="
    $cmds = @(
      @('Flush DNS','ipconfig','/flushdns'),
      @('TCP autotuning normal','netsh','int tcp set global autotuninglevel=normal'),
      @('TCP heuristics disabled','netsh','int tcp set heuristics disabled'),
      @('TCP RSS enabled','netsh','int tcp set global rss=enabled'),
      @('TCP chimney default','netsh','int tcp set global chimney=default'),
      @('TCP ECN disabled','netsh','int tcp set global ecncapability=disabled'),
      @('TCP timestamps disabled','netsh','int tcp set global timestamps=disabled')
    )
    foreach($c in $cmds){
      try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $c[1]; $psi.Arguments = $c[2]
        $psi.RedirectStandardOutput=$true; $psi.RedirectStandardError=$true; $psi.UseShellExecute=$false; $psi.CreateNoWindow=$true
        $p=[System.Diagnostics.Process]::Start($psi); $o=$p.StandardOutput.ReadToEnd(); $e=$p.StandardError.ReadToEnd(); $p.WaitForExit()
        if($p.ExitCode -eq 0){ Write-Log "$($c[0]): OK" 'OK' } else { Write-Log "$($c[0]): aviso/nao suportado (exit $($p.ExitCode))" 'WARN' }
      } catch { Write-Log "$($c[0]): $($_.Exception.Message)" 'WARN' }
    }
    $NetStatusText.Text = "Status: otimizacao aplicada (alguns itens podem nao ser suportados no seu Windows)."
    Write-Log "Otimizacao de internet concluida. Se algo piorar, use 'Restaurar internet (reset)'." 'OK'
  } catch { Write-Log "Erro na otimizacao de internet: $($_.Exception.Message)" 'ERROR' }
  finally { Set-UiBusy $false }
}

function Reset-Internet {
  $confirm = [System.Windows.MessageBox]::Show("Restaurar rede ao padrao?`n`nIsso executa 'netsh winsock reset' e 'netsh int ip reset'.`nPode ser necessario REINICIAR o PC.","Restaurar internet",[System.Windows.MessageBoxButton]::YesNo,[System.Windows.MessageBoxImage]::Warning)
  if ($confirm -ne [System.Windows.MessageBoxResult]::Yes) { Write-Log "Restauracao de internet cancelada." 'WARN'; return }
  Set-UiBusy $true
  try {
    Write-Log "=== RESTAURACAO DE INTERNET (padrao) ==="
    $cmds = @(
      @('Winsock reset','netsh','winsock reset'),
      @('IP reset','netsh','int ip reset'),
      @('Flush DNS','ipconfig','/flushdns')
    )
    foreach($c in $cmds){
      try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $c[1]; $psi.Arguments = $c[2]
        $psi.RedirectStandardOutput=$true; $psi.RedirectStandardError=$true; $psi.UseShellExecute=$false; $psi.CreateNoWindow=$true
        $p=[System.Diagnostics.Process]::Start($psi); $o=$p.StandardOutput.ReadToEnd(); $e=$p.StandardError.ReadToEnd(); $p.WaitForExit()
        Write-Log "$($c[0]): exit $($p.ExitCode)" 'OK'
      } catch { Write-Log "$($c[0]): $($_.Exception.Message)" 'WARN' }
    }
    $NetStatusText.Text = "Status: rede restaurada ao padrao. Reinicie o PC para concluir."
    Write-Log "Restauracao concluida. Reinicie o PC." 'OK'
  } catch { Write-Log "Erro ao restaurar internet: $($_.Exception.Message)" 'ERROR' }
  finally { Set-UiBusy $false }
}

function Renew-Internet {
  Invoke-CmdLogged 'ipconfig /release' 'ipconfig' '/release' $false
  Invoke-CmdLogged 'ipconfig /renew' 'ipconfig' '/renew' $false
  Invoke-CmdLogged 'ipconfig /flushdns' 'ipconfig' '/flushdns' $false
  $NetStatusText.Text = "Status: IP renovado / DNS limpo."
}

# -------------------- Click particles (bolinhas repelindo) --------------------
function New-FxParticle([double]$x, [double]$y) {
  try {
    $size = Get-Random -Minimum 5 -Maximum 12
    $el = New-Object System.Windows.Shapes.Ellipse
    $el.Width = $size; $el.Height = $size
    $brush = New-Object System.Windows.Media.RadialGradientBrush
    $brush.GradientStops.Add((New-Object System.Windows.Media.GradientStop([System.Windows.Media.Color]::FromArgb(240,160,240,255),0.0))) | Out-Null
    $brush.GradientStops.Add((New-Object System.Windows.Media.GradientStop([System.Windows.Media.Color]::FromArgb(40,120,215,255),1.0))) | Out-Null
    $el.Fill = $brush
    $el.Opacity = 0.95
    [System.Windows.Controls.Canvas]::SetLeft($el, ($x - $size/2))
    [System.Windows.Controls.Canvas]::SetTop($el, ($y - $size/2))
    $FxCanvas.Children.Add($el) | Out-Null

    $angle = (Get-Random -Minimum 0 -Maximum 360) * [Math]::PI / 180.0
    $dist = Get-Random -Minimum 30 -Maximum 90
    $dx = [Math]::Cos($angle) * $dist
    $dy = [Math]::Sin($angle) * $dist
    $dur = New-Object System.Windows.Duration([TimeSpan]::FromMilliseconds((Get-Random -Minimum 380 -Maximum 700)))
    $ease = New-Object System.Windows.Media.Animation.QuadraticEase; $ease.EasingMode='EaseOut'

    $ax = New-Object System.Windows.Media.Animation.DoubleAnimation
    $ax.From = ($x - $size/2); $ax.To = ($x + $dx - $size/2); $ax.Duration = $dur; $ax.EasingFunction = $ease
    $ay = New-Object System.Windows.Media.Animation.DoubleAnimation
    $ay.From = ($y - $size/2); $ay.To = ($y + $dy - $size/2); $ay.Duration = $dur; $ay.EasingFunction = $ease
    $ao = New-Object System.Windows.Media.Animation.DoubleAnimation
    $ao.From = 0.95; $ao.To = 0.0; $ao.Duration = $dur

    $animDone = {
      try { $FxCanvas.Children.Remove($el) } catch { }
    }
    $ao.add_Completed($animDone)
    $el.BeginAnimation([System.Windows.Controls.Canvas]::LeftProperty, $ax)
    $el.BeginAnimation([System.Windows.Controls.Canvas]::TopProperty, $ay)
    $el.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $ao)
  } catch { }
}

function Set-UiBusy([bool]$busy) {
  try {
    foreach ($n in @('BtnScanTop','BtnQuickClean','BtnFullOptimize','BtnGameMode','BtnSecurityCheck','BtnCleanTemp','BtnEmptyRecycle','BtnFlushDns','BtnCreateReg','BtnApplyReg','BtnRefreshStartup','BtnOpenTaskMgr','BtnOpenStartupSettings','BtnOpenDefender','BtnMakeAdmin','BtnNetOptimize','BtnNetReset','BtnNetRenew','BtnNetInfo','BtnInternetOptimize','BtnInternetReset','BtnInternetTest','BtnDetectGpu','BtnOpenGpuDriver','BtnCopyGpu','BtnOpenDriverBooster','BtnOpenDriverBoosterKeys','BtnCheckCores','BtnEnableAllCores','BtnResetCores','BtnRefreshCores','BtnCmdSfc','BtnCmdDism','BtnCmdTemp','BtnCmdFlushDns','BtnCmdWsreset')) {
      $c = Get-Variable -Name $n -Scope Script -ErrorAction SilentlyContinue
      if ($c -and $c.Value) { $c.Value.IsEnabled = -not $busy }
    }
    $ActionHint.Text = if ($busy) { "Trabalhando... aguarde." } else { "Pronto." }
    if ($BtnScanTop) { $BtnScanTop.Content = if ($busy) { "Processando..." } else { "Analisar PC" } }
    try { $window.Cursor = if ($busy) { [System.Windows.Input.Cursors]::Wait } else { [System.Windows.Input.Cursors]::Arrow } } catch { }
  } catch { }
}

function Invoke-UiPump {
  try {
    $frame = New-Object System.Windows.Threading.DispatcherFrame
    $cb = [System.Windows.Threading.DispatcherOperationCallback]{ param($f) $f.Continue = $false; return $null }
    [System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, $cb, $frame) | Out-Null
    [System.Windows.Threading.Dispatcher]::PushFrame($frame)
  } catch { }
}

function Invoke-InBackground([scriptblock]$Work, [scriptblock]$OnDone) {
  $ps = [powershell]::Create()
  $null = $ps.AddScript($Work)
  $handle = $ps.BeginInvoke()
  $timer = New-Object System.Windows.Threading.DispatcherTimer
  $timer.Interval = [TimeSpan]::FromMilliseconds(200)
  $state = @{ PS=$ps; Handle=$handle; Timer=$timer; OnDone=$OnDone }
  $timer.Add_Tick({
    try {
      if ($state.Handle.IsCompleted) {
        $state.Timer.Stop()
        $result = $null; $err = $null
        try { $result = $state.PS.EndInvoke($state.Handle) } catch { $err = $_.Exception.Message }
        try { if ($state.PS.Streams.Error.Count -gt 0 -and -not $err) { $err = ($state.PS.Streams.Error | Select-Object -First 1).ToString() } } catch { }
        try { $state.PS.Dispose() } catch { }
        try { & $state.OnDone $result $err } catch { }
      }
    } catch { try { $state.Timer.Stop() } catch { } }
  }.GetNewClosure())
  $timer.Start()
}

function Open-UriSafe([string]$uri, [string]$label) {
  try {
    Start-Process $uri | Out-Null
    Write-Log "$label aberto." 'OK'
  } catch {
    Write-Log "Nao foi possivel abrir ${label}: $($_.Exception.Message)" 'WARN'
  }
}

function Get-TempTargets {
  $list = @()
  $list += [pscustomobject]@{ Name='TEMP do usuario'; Path=$env:TEMP; Pattern='*'; Enabled=[bool]$ChkUserTemp.IsChecked }
  $list += [pscustomobject]@{ Name='TEMP do Windows'; Path='C:\Windows\Temp'; Pattern='*'; Enabled=[bool]$ChkWinTemp.IsChecked }
  $list += [pscustomobject]@{ Name='Prefetch'; Path='C:\Windows\Prefetch'; Pattern='*'; Enabled=[bool]$ChkPrefetch.IsChecked }
  $list += [pscustomobject]@{ Name='Cache de miniaturas'; Path=(Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Explorer'); Pattern='thumbcache_*.db'; Enabled=[bool]$ChkThumbs.IsChecked }
  return $list
}

# -------------------- Mode system (XAML real) --------------------
$script:CurrentMode = 'completo'
function Set-Mode([string]$mode) {
  $script:CurrentMode = $mode
  switch ($mode) {
    'basico' {
      $ModeTitle.Text = "Modo Basico"
      $ModeDesc.Text = "Limpeza segura (temp, miniaturas, DNS, lixeira). Ideal para manutencao rapida."
      $ChkUserTemp.IsChecked=$true; $ChkWinTemp.IsChecked=$false; $ChkPrefetch.IsChecked=$false; $ChkThumbs.IsChecked=$true
      $ChkRecycle.IsChecked=$true; $ChkDns.IsChecked=$true; $ChkWUCache.IsChecked=$false
    }
    'gamer' {
      $ModeTitle.Text = "Modo Jogos"
      $ModeDesc.Text = "Prioriza desempenho (limpeza, DNS, plano Alto desempenho e perfil RAM). Bom antes de jogar."
      $ChkUserTemp.IsChecked=$true; $ChkWinTemp.IsChecked=$true; $ChkPrefetch.IsChecked=$true; $ChkThumbs.IsChecked=$true
      $ChkRecycle.IsChecked=$true; $ChkDns.IsChecked=$true; $ChkWUCache.IsChecked=$false
    }
    'rede' {
      $ModeTitle.Text = "Modo Rede/DNS"
      $ModeDesc.Text = "Foco em rede: limpa DNS e aplica ajustes leves sem mexer em arquivos do sistema."
      $ChkUserTemp.IsChecked=$false; $ChkWinTemp.IsChecked=$false; $ChkPrefetch.IsChecked=$false; $ChkThumbs.IsChecked=$false
      $ChkRecycle.IsChecked=$false; $ChkDns.IsChecked=$true; $ChkWUCache.IsChecked=$false
    }
    default {
      $script:CurrentMode = 'completo'
      $ModeTitle.Text = "Modo Completo"
      $ModeDesc.Text = "Pacote seguro completo: limpeza, rede, energia e verificacao de seguranca."
      $ChkUserTemp.IsChecked=$true; $ChkWinTemp.IsChecked=$true; $ChkPrefetch.IsChecked=$false; $ChkThumbs.IsChecked=$true
      $ChkRecycle.IsChecked=$true; $ChkDns.IsChecked=$true; $ChkWUCache.IsChecked=$false
    }
  }
  Write-Log "Modo selecionado: $($script:CurrentMode)." 'INFO'
}

function Get-RamRegProfile {
  $tag = '8'
  if ($RamProfileCombo -and $RamProfileCombo.SelectedItem) {
    $txt = [string]$RamProfileCombo.SelectedItem.Content
    if ($txt -match '4\s*GB') { $tag = '4' }
    elseif ($txt -match '12\s*GB') { $tag = '12' }
    elseif ($txt -match '16\s*GB') { $tag = '16' }
    elseif ($txt -match '24\s*GB') { $tag = '24' }
    elseif ($txt -match '32\s*GB') { $tag = '32' }
    else { $tag = '8' }
  }
  switch ($tag) {
    '4'  { return @{ Label='4 GB';   IoPage=33554432  } }
    '8'  { return @{ Label='8 GB';   IoPage=67108864  } }
    '12' { return @{ Label='12 GB';  IoPage=134217728 } }
    '16' { return @{ Label='16 GB';  IoPage=134217728 } }
    '24' { return @{ Label='24 GB';  IoPage=268435456 } }
    '32' { return @{ Label='32 GB+'; IoPage=268435456 } }
  }
}

function Refresh-RamPreview {
  try {
    $p = Get-RamRegProfile
    $RamPreviewText.Text = (New-RamRegContent $p)
    $RamStatusText.Text = "Perfil selecionado: $($p.Label). Pronto para gerar .reg."
  } catch { }
}

# -------------------- Admin mode --------------------
$script:AdminUnlocked = $false
function Set-AdminUnlocked([bool]$on) {
  $script:AdminUnlocked = $on
  $AdminContent.Visibility = if ($on) { 'Visible' } else { 'Collapsed' }
  $AdminGateStatus.Text = if ($on) { "Admin ATIVO (desbloqueado nesta sessao)" } else { "Admin bloqueado" }
  $AdminGateStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString($(if($on){'#8FF0C6'}else{'#FFCC7A'}))
  if ($on) {
    $AdminPromptBox.Text = Get-ProgramPromptText
    $AdminWhatBox.Text = Get-ProgramWhatText
    Write-Log "Modo Admin desbloqueado." 'OK'
  } else {
    Write-Log "Modo Admin bloqueado." 'INFO'
  }
}

# -------------------- Wire events (nomes do XAML) --------------------
$BtnScanTop.Add_Click({ Invoke-Scan })
$BtnQuickClean.Add_Click({ Set-Mode 'basico'; Invoke-CleanTemp; Invoke-FlushDns; Update-Dashboard | Out-Null })
$BtnFullOptimize.Add_Click({ Set-Mode 'completo'; Invoke-OptimizeAll })
$BtnGameMode.Add_Click({ Set-Mode 'gamer'; Invoke-OptimizeAll })
$BtnOpenRamPage.Add_Click({ $NavRam.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))) })
$BtnSecurityCheck.Add_Click({ Invoke-DefenderStatus })

$BtnModeQuick.Add_Click({ Set-Mode 'basico' })
$BtnModeFull.Add_Click({ Set-Mode 'completo' })
$BtnModeGame.Add_Click({ Set-Mode 'gamer' })
$BtnModeNet.Add_Click({ Set-Mode 'rede'; Invoke-FlushDns })

$BtnCleanTemp.Add_Click({ Invoke-CleanTemp })
$BtnEmptyRecycle.Add_Click({ Invoke-EmptyRecycleBin })
$BtnFlushDns.Add_Click({ Invoke-FlushDns })
$BtnPowerHigh.Add_Click({ Invoke-PowerPlan })
$BtnPowerBalanced.Add_Click({
  try { powercfg /setactive 381b4222-f694-41f0-9685-ff5bb260df2e | Out-Null; Write-Log "Plano Equilibrado ativado." 'OK' } catch { Write-Log "Falha ao ativar plano Equilibrado." 'WARN' }
})
$BtnPowerSaver.Add_Click({
  try { powercfg /setactive a1841308-3541-4fab-bc81-f71556f20b4a | Out-Null; Write-Log "Plano Economia de energia ativado." 'OK' } catch { Write-Log "Falha ao ativar Economia de energia." 'WARN' }
})
$BtnOpenPower.Add_Click({ Open-UriSafe 'ms-settings:powersleep' 'Opcoes de energia' })
$BtnOpenStorage.Add_Click({ Open-UriSafe 'ms-settings:storagesense' 'Configuracoes de Armazenamento' })

$BtnCreateReg.Add_Click({ Save-RamRegFile | Out-Null; Refresh-RamPreview })
$BtnApplyReg.Add_Click({ Apply-RamRegFile })
$BtnOpenRegFolder.Add_Click({ Open-RegFolder })
$RamProfileCombo.Add_SelectionChanged({ Refresh-RamPreview })

$BtnDefenderStatus.Add_Click({ Invoke-DefenderStatus })
$BtnDefenderScan.Add_Click({ Invoke-DefenderQuickScan })
$BtnOpenDefender.Add_Click({ Open-UriSafe 'windowsdefender:' 'Seguranca do Windows' })
$BtnOpenUpdate.Add_Click({ Open-UriSafe 'ms-settings:windowsupdate' 'Windows Update' })

$BtnRefreshStartup.Add_Click({ Invoke-StartupInfo })
$BtnOpenTaskMgr.Add_Click({
  try { Start-Process taskmgr.exe | Out-Null; Write-Log "Gerenciador de Tarefas aberto." 'OK' } catch { Write-Log "Nao foi possivel abrir o Gerenciador de Tarefas." 'WARN' }
})
$BtnOpenStartupSettings.Add_Click({ Open-UriSafe 'ms-settings:startupapps' 'Apps de Inicializacao' })

$BtnAdminUnlock.Add_Click({
  if ($AdminPasswordBox.Password -eq '1301') {
    $AdminPasswordBox.Password = ''
    Set-AdminUnlocked $true
  } else {
    $AdminGateStatus.Text = "Senha incorreta."
    $AdminGateStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString('#FF8A96')
    Write-Log "Tentativa de desbloqueio Admin falhou (senha incorreta)." 'WARN'
  }
})
$BtnAdminLock.Add_Click({ $AdminPasswordBox.Password = ''; Set-AdminUnlocked $false })

# -------------------- Wire (extra) --------------------
$BtnCheckCores.Add_Click({ Show-CoresStatus })
$BtnEnableAllCores.Add_Click({ Enable-AllCoresBoot })
$BtnResetCores.Add_Click({ Reset-CoresBootDefault })
$BtnOpenMsconfig.Add_Click({ try { Start-Process msconfig.exe | Out-Null; Write-Log 'msconfig aberto.' 'OK' } catch { Write-Log "Falha ao abrir msconfig: $($_.Exception.Message)" 'WARN' } })
# ---- Extra wiring for actual XAML control names ----

# -------------------- UI FX (hover glow + click particles) --------------------
try {
  $script:FxRipples = New-Object System.Collections.Generic.List[object]
  $script:FxLast = [DateTime]::Now
  $fxCanvas = $window.FindName('FxCanvas')
  $glow = $window.FindName('MouseGlow')
  if ($null -ne $fxCanvas) {
    $script:LastWaterRipple = [DateTime]::MinValue
    $script:FxGlow = $glow
    $script:FxPet = $window.FindName('PetSprite')
    $script:FxLane = $window.FindName('PetCanvas')
    $window.Add_PreviewMouseMove({
      param($sender,$e)
      try {
        if($null -eq $glow){ return }
        $pos = $e.GetPosition($fxCanvas)
        [System.Windows.Controls.Canvas]::SetLeft($glow, $pos.X - 60)
        [System.Windows.Controls.Canvas]::SetTop($glow, $pos.Y - 60)
        $glow.Opacity = 0.30
        # onda suave ao mover o mouse (agua sendo empurrada, sem monte de circulos)
        $nowW = [DateTime]::Now
        $dxm = $pos.X - $script:LastMouseX; $dym = $pos.Y - $script:LastMouseY
        $script:LastMouseX = $pos.X; $script:LastMouseY = $pos.Y
        $moveMag = [Math]::Sqrt(($dxm*$dxm) + ($dym*$dym))
        # empurra levemente as ondas proximas (da sensacao de agua reagindo)
        if($moveMag -gt 1.5 -and $script:FxRipples.Count -gt 0){
          $pushR = 110.0; $limit = [Math]::Min($script:FxRipples.Count-1, 18)
          for($pi=0; $pi -le $limit; $pi++){
            $rp = $script:FxRipples[$pi]; if($null -eq $rp -or -not $rp.Water){ continue }
            $ddx = $rp.X - $pos.X; $ddy = $rp.Y - $pos.Y; $dist = [Math]::Sqrt(($ddx*$ddx)+($ddy*$ddy))
            if($dist -lt $pushR -and $dist -gt 0.5){
              $force = (1.0 - ($dist / $pushR)) * ([Math]::Min($moveMag, 22) * 0.22)
              $rp.X = $rp.X + (($ddx / $dist) * $force)
              $rp.Y = $rp.Y + (($ddy / $dist) * $force)
            }
          }
        }
        # cria onda so quando o movimento e significativo (poucas, suaves)
        if(($nowW - $script:LastWaterRipple).TotalMilliseconds -ge 220 -and $moveMag -gt 6){
          $script:LastWaterRipple = $nowW
          $wr = New-Object System.Windows.Shapes.Ellipse
          $wr.Width = 10; $wr.Height = 10
          $wr.Stroke = (Get-Brush 'Accent2')
          $wr.StrokeThickness = 0.8
          $wr.Fill = [System.Windows.Media.Brushes]::Transparent
          $wr.Opacity = 0.16
          $wr.IsHitTestVisible = $false
          [System.Windows.Controls.Canvas]::SetLeft($wr, $pos.X - 5)
          [System.Windows.Controls.Canvas]::SetTop($wr, $pos.Y - 5)
          [void]$fxCanvas.Children.Add($wr)
          $script:FxRipples.Add([pscustomobject]@{ Shape=$wr; Born=$nowW; LifeMs=1200; X=$pos.X; Y=$pos.Y; Dot=$false; Water=$true; MaxScale=4.8; BaseOp=0.16 }) | Out-Null
          # limite baixo para manter leve e sem poluicao visual
          while($fxCanvas.Children.Count -gt 14){
            $oldFx = $fxCanvas.Children[1]; $fxCanvas.Children.RemoveAt(1)
            for($ri=$script:FxRipples.Count-1; $ri -ge 0; $ri--){ if($script:FxRipples[$ri].Shape -eq $oldFx){ $script:FxRipples.RemoveAt($ri); break } }
          }
        }
      } catch {}
    })
    $window.Add_MouseLeave({ try { if($null -ne $glow){ $glow.Opacity = 0 } } catch {} })
    $window.Add_PreviewMouseLeftButtonDown({
      param($sender,$e)
      try {
        $pos = $e.GetPosition($fxCanvas)
        if($null -ne $glow){ $glow.Opacity = 0.38 }
        $nowC = [DateTime]::Now
        # clique: 2 ondas suaves de agua (defasadas, sem particulas)
        $ring = New-Object System.Windows.Shapes.Ellipse
        $ring.Width = 14; $ring.Height = 14
        $ring.Stroke = (Get-Brush 'Accent2')
        $ring.StrokeThickness = 1.0
        $ring.Fill = [System.Windows.Media.Brushes]::Transparent
        $ring.Opacity = 0.24
        $ring.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($ring, $pos.X - 7)
        [System.Windows.Controls.Canvas]::SetTop($ring, $pos.Y - 7)
        [void]$fxCanvas.Children.Add($ring)
        $script:FxRipples.Add([pscustomobject]@{ Shape=$ring; Born=$nowC; LifeMs=1100; X=$pos.X; Y=$pos.Y; Dot=$false; Water=$true; MaxScale=5.6; BaseOp=0.24 }) | Out-Null

        $ring2 = New-Object System.Windows.Shapes.Ellipse
        $ring2.Width = 8; $ring2.Height = 8
        $ring2.Stroke = (Get-Brush 'Accent')
        $ring2.StrokeThickness = 0.75
        $ring2.Fill = [System.Windows.Media.Brushes]::Transparent
        $ring2.Opacity = 0.14
        $ring2.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($ring2, $pos.X - 4)
        [System.Windows.Controls.Canvas]::SetTop($ring2, $pos.Y - 4)
        [void]$fxCanvas.Children.Add($ring2)
        $script:FxRipples.Add([pscustomobject]@{ Shape=$ring2; Born=$nowC.AddMilliseconds(120); LifeMs=1250; X=$pos.X; Y=$pos.Y; Dot=$false; Water=$true; MaxScale=6.8; BaseOp=0.14 }) | Out-Null

        while($fxCanvas.Children.Count -gt 14){
          $old = $fxCanvas.Children[1]; $fxCanvas.Children.RemoveAt(1)
          for($ri=$script:FxRipples.Count-1; $ri -ge 0; $ri--){ if($script:FxRipples[$ri].Shape -eq $old){ $script:FxRipples.RemoveAt($ri); break } }
        }
      } catch {}
    })

    # --- Pet (pixel mascot) state ---
    $script:PetX = 8.0
    $script:PetDir = 1
    $script:PetFrame = 0
    $script:PetLastMove = [DateTime]::Now
    function Get-PetSpritePath([string]$themeName){
      $name = [string]$themeName
      $file = 'pet_blue.png'
      if($name -match '^Vermelho'){ $file = 'pet_red.png' }
      elseif($name -match '^Verde'){ $file = 'pet_green.png' }
      elseif($name -match '^Roxo'){ $file = 'pet_purple.png' }
      else { $file = 'pet_blue.png' }
      $base = $PSScriptRoot
      if([string]::IsNullOrWhiteSpace($base)){
        try { $base = Split-Path -Parent $MyInvocation.MyCommand.Path } catch { $base = (Get-Location).Path }
      }
      return (Join-Path $base ("assets\" + $file))
    }
    function Update-PetTheme([string]$themeName){
      try{
        $img = $window.FindName('PetImage')
        if(-not $img){ $script:PetThemeName = [string]$themeName; return }
        $path = Get-PetSpritePath $themeName
        if(Test-Path -LiteralPath $path){
          $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
          $bmp.BeginInit()
          $bmp.UriSource = New-Object System.Uri($path, [System.UriKind]::Absolute)
          $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
          $bmp.EndInit()
          $bmp.Freeze()
          $img.Source = $bmp
          $img.Opacity = 1
        }
        $script:PetThemeName = [string]$themeName
      } catch {
        # fallback: keep whatever image is there
        $script:PetThemeName = [string]$themeName
      }
    }

    $fxTimer = New-Object System.Windows.Threading.DispatcherTimer
    $fxTimer.Interval = [TimeSpan]::FromMilliseconds(90)
    $fxTimer.Add_Tick({
      try {
        $now = [DateTime]::Now
        # animate pet (walk across the log lane)
        try{
          $pet = $window.FindName('PetSprite')
          $lane = $window.FindName('PetCanvas')
          if($pet -and $lane){
            $laneW = [double]$lane.ActualWidth
            if($laneW -le 40){ $laneW = 260 }
            $maxX = [Math]::Max(8, $laneW - 34)
            $dt = ($now - $script:PetLastMove).TotalMilliseconds
            if($dt -ge 45){
              $script:PetLastMove = $now
              $speed = 1.6
              $script:PetX = $script:PetX + ($speed * $script:PetDir)
              if($script:PetX -ge $maxX){ $script:PetX = $maxX; $script:PetDir = -1 }
              if($script:PetX -le 6){ $script:PetX = 6; $script:PetDir = 1 }
              $script:PetFrame++
              $bob = if(($script:PetFrame % 12) -lt 6){ 0 } else { 1 }
              [System.Windows.Controls.Canvas]::SetLeft($pet, [double]$script:PetX)
              [System.Windows.Controls.Canvas]::SetTop($pet, [double]$bob)
              $sx = if($script:PetDir -ge 0){ 1 } else { -1 }
              $st = New-Object System.Windows.Media.ScaleTransform($sx,1)
              $pet.RenderTransformOrigin = [System.Windows.Point]::new(0.5,0.5)
              $pet.RenderTransform = $st
            }
          }
        } catch {}

        $script:FxLast = $now
        $hasFx = ($script:FxRipples.Count -gt 0 -or ($null -ne $glow -and $glow.Opacity -gt 0.04))
        if($hasFx){
        for($i=$script:FxRipples.Count-1; $i -ge 0; $i--){
          $r = $script:FxRipples[$i]
          $age = ($now - $r.Born).TotalMilliseconds
          $t = [Math]::Min(1.0, $age / [double]$r.LifeMs)
          if($t -ge 1.0){ try { $fxCanvas.Children.Remove($r.Shape) } catch {}; $script:FxRipples.RemoveAt($i); continue }
          if($r.Dot){
            $nx = $r.X + ($r.VX * $age / 1000.0)
            $ny = $r.Y + ($r.VY * $age / 1000.0)
            [System.Windows.Controls.Canvas]::SetLeft($r.Shape, $nx - 2)
            [System.Windows.Controls.Canvas]::SetTop($r.Shape, $ny - 2)
            $r.Shape.Opacity = 0.35 * (1.0 - $t)
          } else {
            if($r.Core){
              $size = 10 + (26 * $t)
              $r.Shape.Width = $size; $r.Shape.Height = $size
              [System.Windows.Controls.Canvas]::SetLeft($r.Shape, $r.X - ($size/2))
              [System.Windows.Controls.Canvas]::SetTop($r.Shape, $r.Y - ($size/2))
              $r.Shape.Opacity = 0.35 * (1.0 - $t)
            } elseif($r.Water){
              # onda suave (ease-out) - sensacao de agua
              $te = 1.0 - [Math]::Pow((1.0 - $t), 3.0)
              $maxS = 150
              try { if($r.MaxScale -and [double]$r.MaxScale -gt 0){ $maxS = [double]$r.MaxScale * 28 } } catch {}
              $size = 10 + ($maxS * $te)
              $r.Shape.Width = $size; $r.Shape.Height = $size
              [System.Windows.Controls.Canvas]::SetLeft($r.Shape, $r.X - ($size/2))
              [System.Windows.Controls.Canvas]::SetTop($r.Shape, $r.Y - ($size/2))
              $fade = [Math]::Pow((1.0 - $t), 1.6)
              $baseOp = 0.20
              try { if($r.BaseOp){ $baseOp = [double]$r.BaseOp } } catch {}
              $r.Shape.Opacity = $baseOp * $fade
              $r.Shape.StrokeThickness = [Math]::Max(0.3, 1.1 * [Math]::Pow((1.0 - $t), 1.2))
            } else {
              $size = 18 + (96 * $t)
              $r.Shape.Width = $size; $r.Shape.Height = $size
              [System.Windows.Controls.Canvas]::SetLeft($r.Shape, $r.X - ($size/2))
              [System.Windows.Controls.Canvas]::SetTop($r.Shape, $r.Y - ($size/2))
              $r.Shape.Opacity = 0.65 * (1.0 - $t)
              $r.Shape.StrokeThickness = [Math]::Max(0.6, 1.8 * (1.0 - ($t*0.6)))
            }
          }
        }
        if($null -ne $glow -and $glow.Opacity -gt 0.28){ $glow.Opacity = [Math]::Max(0.28, $glow.Opacity - 0.005) }
        }
      } catch {}
    })
    $window.Add_Closed({ try { $fxTimer.Stop() } catch {} })
    $fxTimer.Start()
  }
} catch { }

# -------------------- Drivers / GPU --------------------
function Get-GpuInfoList {
  $list = @()
  try {
    $gpus = Get-CimInstance Win32_VideoController -ErrorAction Stop
    foreach($g in $gpus){
      $name = [string]$g.Name
      $ver = [string]$g.DriverVersion
      $date = ''
      try { if($g.DriverDate){ $date = ([DateTime]$g.DriverDate).ToString('yyyy-MM-dd') } } catch {}
      $ram = ''
      try { if($g.AdapterRAM -and [int64]$g.AdapterRAM -gt 0){ $ram = Format-Bytes ([double][int64]$g.AdapterRAM) } } catch {}
      $list += [pscustomobject]@{ Name=$name; DriverVersion=$ver; DriverDate=$date; Ram=$ram }
    }
  } catch {
    try {
      $gpus = Get-WmiObject Win32_VideoController -ErrorAction SilentlyContinue
      foreach($g in $gpus){ $list += [pscustomobject]@{ Name=[string]$g.Name; DriverVersion=[string]$g.DriverVersion; DriverDate=''; Ram='' } }
    } catch {}
  }
  return ,$list
}

function Get-GpuInfo {
  $raw = Get-GpuInfoList
  # normaliza (Get-GpuInfoList pode retornar ,$list)
  $items = @()
  foreach($x in @($raw)){
    if($null -eq $x){ continue }
    if($x -is [System.Array] -and -not ($x.PSObject.Properties['Name'])){
      foreach($y in $x){ if($null -ne $y){ $items += $y } }
    } else {
      $items += $x
    }
  }
  $primary = $null
  if($items.Count -gt 0){
    $primary = $items | Where-Object { $_.Name -and $_.Name -notmatch 'Microsoft Basic|Remote Display|Virtual' } | Select-Object -First 1
    if(-not $primary){ $primary = $items[0] }
  }
  $name = if($primary){ [string]$primary.Name } else { '' }
  $short = $name
  if($short){
    $short = $short -replace 'NVIDIA\s+','' -replace 'AMD\s+','' -replace 'Intel\(R\)\s+','Intel ' -replace '\s+\(TM\)|\s+\(R\)',''
    $short = $short.Trim()
    if($short.Length -gt 28){ $short = $short.Substring(0,25) + '...' }
  }
  return [pscustomobject]@{ Name=$name; Short=$short; Items=$items; Count=$items.Count }
}

function Get-GpuDriverUrl([string]$gpuName){
  $n = ($gpuName | ForEach-Object { $_.ToLowerInvariant() })
  if($n -match 'nvidia|geforce|rtx|gtx|quadro|tesla'){ return 'https://www.nvidia.com/Download/index.aspx' }
  if($n -match 'amd|radeon|rx |vega|ryzen.*graphics'){ return 'https://www.amd.com/en/support' }
  if($n -match 'intel|arc|uhd|iris|hd graphics'){ return 'https://www.intel.com/content/www/us/en/download-center/home.html' }
  return 'https://www.google.com/search?q=' + [Uri]::EscapeDataString(($gpuName + ' driver download official'))
}

$script:LastDetectedGpu = $null
function Update-GpuInfoUi {
  try {
    $gpus = Get-GpuInfoList
    if(-not $gpus -or @($gpus).Count -eq 0){
      if($GpuStatus){ $GpuStatus.Text = 'GPU detectada: nao foi possivel detectar (tente como Administrador).'; $GpuStatus.Foreground = (Get-Brush 'Warn') }
      $script:LastDetectedGpu = $null
      return
    }
    $script:LastDetectedGpu = $gpus[0].Name
    try {
      if($GpuValue){
        $dashName = [string]$gpus[0].Name
        $short = $dashName
        if($short.Length -gt 28){ $short = $short.Substring(0,25) + '...' }
        $GpuValue.Text = $short
        $GpuValue.ToolTip = $dashName
      }
      if($GpuSub){ $GpuSub.Text = 'clique em "Drivers / GPU" para atualizar' }
    } catch {}
    $lines = @()
    $i = 0
    foreach($g in @($gpus)){
      $i++
      $parts = @("$i) $($g.Name)")
      if($g.DriverVersion){ $parts += "Driver: $($g.DriverVersion)" }
      if($g.DriverDate){ $parts += "Data: $($g.DriverDate)" }
      if($g.Ram){ $parts += "VRAM: $($g.Ram)" }
      $lines += ($parts -join "  |  ")
    }
    $url = Get-GpuDriverUrl $script:LastDetectedGpu
    $lines += ""
    $lines += "Site recomendado: $url"
    if($GpuStatus){
      $GpuStatus.Text = ($lines -join [Environment]::NewLine)
      $GpuStatus.Foreground = (Get-Brush 'Text')
    }
    if($GpuDriverHint){
      $GpuDriverHint.Text = "Dica: escolha o driver 'Game Ready/Studio' (NVIDIA) ou 'Adrenalin' (AMD) ou 'Arc/UHD' (Intel) conforme sua GPU."
      $GpuDriverHint.Foreground = (Get-Brush 'Muted')
    }
    Write-Log ("GPU detectada: " + $script:LastDetectedGpu) 'OK'
  } catch {
    if($GpuStatus){ $GpuStatus.Text = "Erro ao detectar GPU: $($_.Exception.Message)"; $GpuStatus.Foreground = (Get-Brush 'Danger') }
    Write-Log ("Erro ao detectar GPU: " + $_.Exception.Message) 'WARN'
  }
}

if($BtnDetectGpu){
  $BtnDetectGpu.Add_Click({
    try { Update-GpuInfoUi } catch { Write-Log ("Falha detectar GPU: " + $_.Exception.Message) 'WARN' }
  })
}
if($BtnOpenGpuDriver){
  $BtnOpenGpuDriver.Add_Click({
    try {
      $name = $script:LastDetectedGpu
      if(-not $name){
        $gpus = Get-GpuInfoList
        if($gpus -and @($gpus).Count -gt 0){ $name = $gpus[0].Name; $script:LastDetectedGpu = $name }
      }
      $url = if($name){ Get-GpuDriverUrl $name } else { 'https://www.nvidia.com/Download/index.aspx' }
      Start-Process $url | Out-Null
      Write-Log "Site do driver aberto: $url" 'OK'
      if($GpuStatus -and $name){ $GpuStatus.Text = ("GPU: $name" + [Environment]::NewLine + "Site recomendado: $url (aberto no navegador)"); $GpuStatus.Foreground = (Get-Brush 'Text') }
    } catch { Write-Log ("Falha ao abrir site do driver: " + $_.Exception.Message) 'WARN' }
  })
}
if($BtnCopyGpu){
  $BtnCopyGpu.Add_Click({
    try {
      $name = $script:LastDetectedGpu
      if(-not $name){ $gpus = Get-GpuInfoList; if($gpus -and @($gpus).Count -gt 0){ $name = $gpus[0].Name; $script:LastDetectedGpu = $name } }
      if($name){
        Set-Clipboard -Value $name
        Write-Log "Nome da GPU copiado: $name" 'OK'
        if($GpuStatus){ $GpuStatus.Text = ("GPU copiada: $name" + [Environment]::NewLine + "(cole no site do fabricante para achar o driver certo)"); $GpuStatus.Foreground = (Get-Brush 'Text') }
      } else {
        Write-Log "Nenhuma GPU detectada para copiar." 'WARN'
      }
    } catch { Write-Log ("Falha ao copiar GPU: " + $_.Exception.Message) 'WARN' }
  })
}
if($BtnOpenDriverBooster){
  $BtnOpenDriverBooster.Add_Click({
    try {
      Start-Process 'https://www.iobit.com/en/driver-booster.php' | Out-Null
      Write-Log "Site do Driver Booster aberto." 'OK'
    } catch { Write-Log ("Falha ao abrir Driver Booster: " + $_.Exception.Message) 'WARN' }
  })
}
if($BtnOpenDriverBoosterKeys){
  $BtnOpenDriverBoosterKeys.Add_Click({
    try {
      $q = [Uri]::EscapeDataString('driver booster pro license key ativacao 2026')
      Start-Process ("https://www.youtube.com/results?search_query=" + $q) | Out-Null
      Write-Log "YouTube aberto para procurar chave de ativacao do Driver Booster." 'OK'
    } catch { Write-Log ("Falha ao abrir YouTube: " + $_.Exception.Message) 'WARN' }
  })
}
# --- Extra wiring for added controls (safe/no-op if missing) ---
$script:CmdJob = $null
$script:CmdPollTimer = $null
function Invoke-CmdPresetRun {
  try {
    if ($script:CmdJob) { Write-Log 'CMD: ja existe um comando em execucao. Aguarde terminar.' 'WARN'; return }
    $preset = if ($CmdPresetCombo -and $CmdPresetCombo.SelectedItem) { [string]$CmdPresetCombo.SelectedItem.Content } else { '' }
    $custom = if ($CmdInput) { [string]$CmdInput.Text } else { '' }
    $cmd = if (-not [string]::IsNullOrWhiteSpace($custom)) { $custom } elseif ($preset -match 'SFC') { 'sfc /scannow' } elseif ($preset -match 'DISM') { 'DISM /Online /Cleanup-Image /RestoreHealth' } elseif ($preset -match 'DNS') { 'ipconfig /flushdns' } elseif ($preset -match 'Rede') { 'ipconfig /all' } elseif ($preset -match 'IP') { 'ipconfig /release && ipconfig /renew' } elseif ($preset -match 'Temp') { 'echo Limpando TEMP... & del /q/f/s %TEMP%\*' } else { $preset }
    if ([string]::IsNullOrWhiteSpace($cmd)) { Write-Log 'CMD: nenhum comando informado.' 'WARN'; return }
    Write-Log "CMD: executando: $cmd"
    if ($CmdOutput) { $CmdOutput.Text = "Executando...`r`n$cmd" }
    if ($CmdRunBtn) { $CmdRunBtn.IsEnabled = $false }
    if ($BtnCmdRun) { $BtnCmdRun.IsEnabled = $false }
    $script:CmdJob = Start-Job -ScriptBlock { param($c) cmd.exe /c $c 2>&1 | Out-String } -ArgumentList $cmd
    if (-not $script:CmdPollTimer) {
      $script:CmdPollTimer = New-Object System.Windows.Threading.DispatcherTimer
      $script:CmdPollTimer.Interval = [TimeSpan]::FromMilliseconds(350)
      $script:CmdPollTimer.Add_Tick({
        try {
          if (-not $script:CmdJob) { $script:CmdPollTimer.Stop(); return }
          if ($script:CmdJob.State -in @('Completed','Failed','Stopped')) {
            $out = ''
            try { $out = Receive-Job -Job $script:CmdJob -ErrorAction SilentlyContinue | Out-String } catch { $out = $_.Exception.Message }
            try { Remove-Job -Job $script:CmdJob -Force -ErrorAction SilentlyContinue } catch {}
            $script:CmdJob = $null
            if ($CmdOutput) { $CmdOutput.Text = $out }
            if ($CmdRunBtn) { $CmdRunBtn.IsEnabled = $true }
            if ($BtnCmdRun) { $BtnCmdRun.IsEnabled = $true }
            $script:CmdPollTimer.Stop()
            Write-Log "CMD: concluido."
          }
        } catch {
          try { if ($script:CmdJob) { Remove-Job -Job $script:CmdJob -Force -ErrorAction SilentlyContinue } } catch {}
          $script:CmdJob = $null
          if ($CmdRunBtn) { $CmdRunBtn.IsEnabled = $true }
          if ($BtnCmdRun) { $BtnCmdRun.IsEnabled = $true }
          try { $script:CmdPollTimer.Stop() } catch {}
          Write-Log "CMD erro: $($_.Exception.Message)" 'WARN'
        }
      })
    }
    $script:CmdPollTimer.Stop(); $script:CmdPollTimer.Start()
  } catch {
    try { if ($script:CmdJob) { Remove-Job -Job $script:CmdJob -Force -ErrorAction SilentlyContinue } } catch {}
    $script:CmdJob = $null
    if ($CmdRunBtn) { $CmdRunBtn.IsEnabled = $true }
    if ($BtnCmdRun) { $BtnCmdRun.IsEnabled = $true }
    Write-Log "CMD erro: $($_.Exception.Message)" 'WARN'
  }
}
if ($CmdRunBtn) { $CmdRunBtn.Add_Click({ Invoke-CmdPresetRun }) }
if ($BtnCmdRun) { $BtnCmdRun.Add_Click({ Invoke-CmdPresetRun }) }
if ($BtnCmdOpenCmd) { $BtnCmdOpenCmd.Add_Click({ Start-Process cmd.exe }) }
if ($BtnOpenNetSettings) { $BtnOpenNetSettings.Add_Click({ Start-Process 'ms-settings:network-status' }) }
if ($BtnOpenUserAccounts) { $BtnOpenUserAccounts.Add_Click({ Start-Process 'netplwiz.exe' }) }
if ($BtnOpenUAC) { $BtnOpenUAC.Add_Click({ Start-Process 'UserAccountControlSettings.exe' }) }
if ($BtnOpenStartupApps) { $BtnOpenStartupApps.Add_Click({ Start-Process 'ms-settings:startupapps' }) }
# Map cmd quick buttons to preset+run
$cmdMap = @{ BtnCmd1='sfc /scannow'; BtnCmd2='DISM /Online /Cleanup-Image /RestoreHealth'; BtnCmd3='ipconfig /flushdns'; BtnCmd4='ipconfig /all'; BtnCmd5='netsh winsock reset'; BtnCmd6='chkdsk C: /scan'; BtnCmd7='systeminfo'; BtnCmd8='winget upgrade --all' }
foreach ($k in $cmdMap.Keys) {
  $btn = Get-Variable -Name $k -Scope Script -ErrorAction SilentlyContinue
  if ($btn -and $btn.Value) {
    $cmdText = $cmdMap[$k]
    $btn.Value.Add_Click({ param($s,$e) if ($CmdInput) { $CmdInput.Text = $cmdText }; Invoke-CmdPresetRun }.GetNewClosure())
  }
}
# Sync internet status label from NetStatusText when present
if ($InternetStatus -and $NetStatusText) { $InternetStatus.Text = $NetStatusText.Text }
# Populate core/plan labels safely
if ($CoreCountLabel) { $CoreCountLabel.Text = "Nucleos logicos: $([Environment]::ProcessorCount)" }
if ($CorePlanStatus) { $CorePlanStatus.Text = 'Plano: padrao (sem limite forcado detectado na UI).' }
if ($AdminProfileText) { $AdminProfileText.Text = "Usuario: $env:USERNAME" }
if ($AdminActionStatus) { $AdminActionStatus.Text = if (Get-IsAdmin) { 'Status: administrador' } else { 'Status: sem privilegios de admin' } }


# -------------------- Theme + Log toggle --------------------
$script:LogVisible = $true
function Set-BrushColor([string]$Key, [string]$Hex){
  try {
    $b = $window.Resources[$Key]
    if ($null -ne $b -and $b -is [System.Windows.Media.SolidColorBrush]) {
      $b.Color = ([System.Windows.Media.ColorConverter]::ConvertFromString($Hex))
    }
  } catch {}
}
function Get-ThemeColors([string]$Name){
  switch ($Name) {
    'Vermelho' {
      return @{ Accent='#FF7A7A'; Accent2='#FFB199'; OnAccent='#2A0A0D'; OnDanger='#2A0A0D'; Good='#9EF0A8'; Warn='#FFD08A'; Danger='#FF6B7A'; Text='#FFF1F2'; Muted='#E8C9CF'; Panel='#1A1216'; Card='#22171B'; Card2='#1B1216'; Line='#4A2A33'; Bg='#140D10'; Bg0='#1A1013'; Bg1='#231316'; Bg2='#140D10'; SidebarTop='#201317'; SidebarBottom='#170F12'; LogBg='#120C0F'; InputBg='#1A1215'; PanelAlt='#1C1418'; CardAltBrush='#1A1216'; HeroA='#3A1A22'; HeroB='#261317'; HeroLine='#6A3140'; NavHover='#352026'; NavActive='#3D1F28'; NavActiveLine='#7A3A4A'; BtnHover='#3A2028'; BtnPress='#45242E'; AccentSoft='#7A3A45'; GoodBrush='#9EF0A8'; LineBrush='#4A2A33' }
    }
    'Verde' {
      return @{ Accent='#34D399'; Accent2='#6EE7B7'; OnAccent='#062A1C'; OnDanger='#2A0A0D'; Good='#4ADE80'; Warn='#FCD34D'; Danger='#FB7185'; Text='#ECFDF5'; Muted='#A7D7C4'; Panel='#0F1A16'; Card='#14231D'; Card2='#10201A'; Line='#234136'; Bg='#0A1411'; Bg0='#0C1814'; Bg1='#12221B'; Bg2='#0A1411'; SidebarTop='#12211A'; SidebarBottom='#0D1915'; LogBg='#0D1814'; InputBg='#12201A'; PanelAlt='#14241D'; CardAltBrush='#13251D'; HeroA='#163D2D'; HeroB='#112D22'; HeroLine='#2E6B52'; NavHover='#1A332A'; NavActive='#1E3D31'; NavActiveLine='#3A7A5E'; BtnHover='#1E3D31'; BtnPress='#255243'; AccentSoft='#2F7A5D'; GoodBrush='#4ADE80'; LineBrush='#234136' }
    }
    'Roxo' {
      return @{ Accent='#C084FC'; Accent2='#818CF8'; OnAccent='#1A0824'; OnDanger='#2A0A0D'; Good='#86EFAC'; Warn='#FCD34D'; Danger='#FB7185'; Text='#F5F1FF'; Muted='#E3D8F2'; Panel='#171326'; Card='#1D1731'; Card2='#18132A'; Line='#3D2E66'; Bg='#100C1C'; Bg0='#140F24'; Bg1='#1A1330'; Bg2='#110D1F'; SidebarTop='#1A1430'; SidebarBottom='#130F24'; LogBg='#110D1D'; InputBg='#16122A'; PanelAlt='#19142B'; CardAltBrush='#17122A'; HeroA='#2D1E52'; HeroB='#20163D'; HeroLine='#5B3FA3'; NavHover='#2B2148'; NavActive='#34275A'; NavActiveLine='#6D52B8'; BtnHover='#312555'; BtnPress='#3A2C63'; AccentSoft='#6D4BAA'; GoodBrush='#86EFAC'; LineBrush='#3D2E66' }
    }
    Default {
      return @{ Accent='#7FE6C5'; Accent2='#8EC5FF'; OnAccent='#07261D'; OnDanger='#2A0A0D'; Good='#8FF0C6'; Warn='#FFCC7A'; Danger='#FF8A96'; Text='#ECF4FB'; Muted='#97AFC7'; Panel='#121B28'; Card='#162233'; Card2='#111C2A'; Line='#24364C'; Bg='#0A1018'; Bg0='#0B1220'; Bg1='#101A2A'; Bg2='#0C1622'; SidebarTop='#151F2E'; SidebarBottom='#101925'; LogBg='#0A121B'; InputBg='#0F1824'; PanelAlt='#121B27'; CardAltBrush='#101A27'; HeroA='#18314D'; HeroB='#13243A'; HeroLine='#2B4D73'; NavHover='#1D3148'; NavActive='#1A2D42'; NavActiveLine='#355274'; BtnHover='#1F334A'; BtnPress='#223A55'; AccentSoft='#2A6F96'; GoodBrush='#8FF0C6'; LineBrush='#24364C' }
    }
  }
}
function Apply-Theme([string]$Name){
  $t = Get-ThemeColors $Name
  foreach($k in $t.Keys){
    try {
      $v = [string]$t[$k]
      $existing = $window.Resources[$k]
      if($existing -is [System.Windows.Media.Color]){
        $window.Resources[$k] = [System.Windows.Media.ColorConverter]::ConvertFromString($v)
      } else {
        # Brush or missing: replace (XamlReader brushes are frozen/sealed)
        # Use ::new() (raw .NET) to avoid PSObject wrapping that breaks WPF typed DP coercion.
        $color = [System.Windows.Media.ColorConverter]::ConvertFromString($v)
        $brush = [System.Windows.Media.SolidColorBrush]::new($color)
        $window.Resources[$k] = $brush
      }
    } catch {}
  }
  # window background
  try{
    $bg0 = [System.Windows.Media.ColorConverter]::ConvertFromString([string]$t.Bg0)
    $bg1 = [System.Windows.Media.ColorConverter]::ConvertFromString([string]$t.Bg1)
    $bg2 = [System.Windows.Media.ColorConverter]::ConvertFromString([string]$t.Bg2)
    $gb = [System.Windows.Media.LinearGradientBrush]::new()
    $gb.StartPoint = [System.Windows.Point]::new(0,0); $gb.EndPoint = [System.Windows.Point]::new(1,1)
    [void]$gb.GradientStops.Add([System.Windows.Media.GradientStop]::new($bg0,0))
    [void]$gb.GradientStops.Add([System.Windows.Media.GradientStop]::new($bg1,0.45))
    [void]$gb.GradientStops.Add([System.Windows.Media.GradientStop]::new($bg2,1))
    $window.Background = $gb
  }catch{}
  # sidebar gradient
  try{
    $sb = $window.FindName('SidebarBorder')
    if($sb){
      $s0 = [System.Windows.Media.ColorConverter]::ConvertFromString([string]$t.SidebarTop)
      $s1 = [System.Windows.Media.ColorConverter]::ConvertFromString([string]$t.SidebarBottom)
      $sg = [System.Windows.Media.LinearGradientBrush]::new()
      $sg.StartPoint = [System.Windows.Point]::new(0,0); $sg.EndPoint = [System.Windows.Point]::new(0,1)
      [void]$sg.GradientStops.Add([System.Windows.Media.GradientStop]::new($s0,0))
      [void]$sg.GradientStops.Add([System.Windows.Media.GradientStop]::new($s1,1))
      $sb.Background = $sg
    }
  }catch{}
  try{ if($LogBox){ $LogBox.Background = $window.TryFindResource('LogBg'); $LogBox.Foreground = $window.TryFindResource('Text') } }catch{}
  # re-sync nav active colors with current theme
  try{
    if($script:CurrentPage){ Set-ActiveNav $script:CurrentPage } else { Set-ActiveNav 'Dashboard' }
  }catch{}
  # mouse glow follows theme accent (rebuild brush to avoid frozen XAML brush)
  try {
    $mg = $window.FindName('MouseGlow')
    if($mg){
      $c1 = [System.Windows.Media.ColorConverter]::ConvertFromString([string]$t.Accent)
      $c2 = [System.Windows.Media.ColorConverter]::ConvertFromString([string]$t.Accent2)
      $cMid = [System.Windows.Media.ColorConverter]::ConvertFromString([string]$t.Accent2)
      $c1.A = 140; $cMid.A = 75; $c2.A = 0
      $rgb = [System.Windows.Media.RadialGradientBrush]::new()
      $rgb.GradientOrigin = [System.Windows.Point]::new(0.35,0.35)
      $rgb.Center = [System.Windows.Point]::new(0.35,0.35)
      $rgb.RadiusX = 0.75; $rgb.RadiusY = 0.75
      [void]$rgb.GradientStops.Add([System.Windows.Media.GradientStop]::new($c1,0.0))
      [void]$rgb.GradientStops.Add([System.Windows.Media.GradientStop]::new($cMid,0.35))
      [void]$rgb.GradientStops.Add([System.Windows.Media.GradientStop]::new($c2,1.0))
      $mg.Fill = $rgb
    }
  } catch {}
  # logo glow + gradient follow theme (rebuild to avoid frozen stops)
  try {
    $lg = $window.FindName('LogoGlowFx')
    if($lg){ $lg.Color = [System.Windows.Media.ColorConverter]::ConvertFromString([string]$t.Accent2) }
    $lga = $window.FindName('LogoGradA')
    $lgb = $window.FindName('LogoGradB')
    $cA = [System.Windows.Media.ColorConverter]::ConvertFromString([string]$t.Accent)
    $cB = [System.Windows.Media.ColorConverter]::ConvertFromString([string]$t.Accent2)
    if($lga -and -not $lga.IsFrozen){ $lga.Color = $cA }
    if($lgb -and -not $lgb.IsFrozen){ $lgb.Color = $cB }
    $le = $window.FindName('LogoEllipse')
    if($le){
      $lgBrush = [System.Windows.Media.LinearGradientBrush]::new()
      $lgBrush.StartPoint = [System.Windows.Point]::new(0,0)
      $lgBrush.EndPoint = [System.Windows.Point]::new(1,1)
      [void]$lgBrush.GradientStops.Add([System.Windows.Media.GradientStop]::new($cA,0))
      [void]$lgBrush.GradientStops.Add([System.Windows.Media.GradientStop]::new($cB,1))
      $le.Fill = $lgBrush
    }
  } catch {}
  # pet mascot follows theme
  try { Update-PetTheme $Name } catch {}
}

if($ThemeCombo){
  $ThemeCombo.Add_SelectionChanged({
    try {
      $name = if($ThemeCombo.SelectedItem){ [string]$ThemeCombo.SelectedItem.Content } else { 'Azul (padrao)' }
      Apply-Theme $name
    } catch { Write-Log ("Falha ao aplicar tema: " + $_.Exception.Message) 'WARN' }
  })
  # apply default once
  try { Apply-Theme 'Azul (padrao)' } catch {}
  try { Set-ActiveNav 'Dashboard' } catch {}
}
# boot: carregar dados iniciais + scan automatico (nao trava a abertura)
try { Update-GpuInfoUi } catch {}
try { Update-Dashboard | Out-Null } catch {}
# monitoramento em tempo real (CPU/RAM/Disco) - leve (cache + intervalo maior)
$script:CachedTotalRam = 0
$script:CachedDiskTotal = 0
$script:CpuCounter = $null
try { $script:CpuCounter = New-Object System.Diagnostics.PerformanceCounter('Processor','% Processor Time','_Total'); $null = $script:CpuCounter.NextValue() } catch { $script:CpuCounter = $null }
# --- coleta de metricas em BACKGROUND (evita travar a UI) ---
function Get-MetricsSnapshot {
  $out = [ordered]@{ CpuPct=0; RamPct=0; RamUsed=0.0; RamTotal=0.0; DiskFreePct=0; DiskFree=0.0; GpuName=$null; GpuShort=$null }
  try {
    try {
      $cpuRaw = $null
      # fonte 1: contador de desempenho formatado (tempo real, independente de idioma) - funciona em PT-BR
      try {
        $p = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -ErrorAction Stop | Where-Object { $_.Name -eq '_Total' } | Select-Object -First 1
        if($p){ $cpuRaw = $p.PercentProcessorTime }
      } catch {}
      # fonte 2: ProcessorInformation (alguns sistemas)
      if($null -eq $cpuRaw){
        try {
          $p2 = Get-CimInstance Win32_PerfFormattedData_Counters_ProcessorInformation -ErrorAction Stop | Where-Object { $_.Name -eq '_Total' } | Select-Object -First 1
          if($p2){ $cpuRaw = $p2.PercentProcessorTime }
        } catch {}
      }
      # fonte 3: LoadPercentage (fallback)
      if($null -eq $cpuRaw){
        try {
          $avg = (Get-CimInstance Win32_Processor -ErrorAction Stop | Measure-Object -Property LoadPercentage -Average).Average
          if($null -ne $avg){ $cpuRaw = $avg }
        } catch {}
      }
      # fonte 4: Get-Counter (pode falhar em PT-BR por nome localizado, mas tentamos)
      if($null -eq $cpuRaw){
        try { $cpuRaw = (Get-Counter '\Processor(_Total)\% Processor Time' -ErrorAction Stop).CounterSamples.CookedValue } catch {}
      }
      if($null -ne $cpuRaw){ $out.CpuPct = [int][math]::Round([double]$cpuRaw) }
    } catch { $out.CpuPct = 0 }
    try {
      $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
      $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
      $out.RamTotal = [double]$cs.TotalPhysicalMemory
      $free = [double]$os.FreePhysicalMemory * 1KB
      $out.RamUsed = $out.RamTotal - $free
      if($out.RamTotal -gt 0){ $out.RamPct = [int][math]::Round(($out.RamUsed / $out.RamTotal) * 100) }
    } catch {}
    try {
      $disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'" -ErrorAction Stop | Select-Object -First 1
      $out.DiskFree = [double]$disk.FreeSpace
      $dt = [double]$disk.Size
      if($dt -gt 0){ $out.DiskFreePct = [int][math]::Round(($out.DiskFree / $dt) * 100) }
    } catch {}
    try {
      $g = Get-CimInstance Win32_VideoController -ErrorAction Stop | Where-Object { $_.Name -and $_.Name -notmatch 'Microsoft Basic|Remote Display|Virtual' } | Select-Object -First 1
      if(-not $g){ $g = Get-CimInstance Win32_VideoController -ErrorAction Stop | Select-Object -First 1 }
      if($g -and $g.Name){
        $n = [string]$g.Name
        $out.GpuName = $n
        $short = $n
        if($short.Length -gt 28){ $short = $short.Substring(0,25) + '...' }
        $out.GpuShort = $short
      }
    } catch {}
  } catch {}
  return [pscustomobject]$out
}

$script:MetricsBusy = $false
function Update-RealtimeMetrics {
  if($script:MetricsBusy){ return }
  $script:MetricsBusy = $true
  try {
    $ps = [powershell]::Create()
    $null = $ps.AddScript((${function:Get-MetricsSnapshot}.ToString()) + [Environment]::NewLine + 'Get-MetricsSnapshot')
    $handle = $ps.BeginInvoke()
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(200)
    $state = @{ Ps=$ps; Handle=$handle; Ticks=0; Timer=$timer }
    # IMPORTANTE: sem GetNewClosure() para manter acesso as variaveis de UI do script
    $timer.Add_Tick({
      try {
        $state.Ticks++
        if($state.Handle.IsCompleted){
          $state.Timer.Stop()
          $snap = $null
          try { $snap = $state.Ps.EndInvoke($state.Handle) | Select-Object -Last 1 } catch {}
          try { $state.Ps.Dispose() } catch {}
          $script:MetricsBusy = $false
          if($snap){
            try {
              if($CpuValue){ $CpuValue.Text = "$($snap.CpuPct)%"; $CpuSub.Text = "uso em tempo real" }
              if($RamValue){ $RamValue.Text = "$($snap.RamPct)%"; $RamSub.Text = "$(Format-Bytes $snap.RamUsed) de $(Format-Bytes $snap.RamTotal)" }
              if($DiskValue){ $DiskValue.Text = "$($snap.DiskFreePct)% livre"; $DiskSub.Text = "$(Format-Bytes $snap.DiskFree) livres" }
              if($GpuValue -and $snap.GpuName -and ($GpuValue.Text -eq '--' -or $GpuValue.Text -eq 'Detectando...' -or $GpuValue.Text -eq 'Nao detectada' -or [string]::IsNullOrWhiteSpace([string]$GpuValue.Text))){
                $GpuValue.Text = [string]$snap.GpuShort
                $GpuValue.ToolTip = [string]$snap.GpuName
                $GpuValue.Foreground = (Get-Brush 'Text')
                $script:LastDetectedGpu = [string]$snap.GpuName
                if($GpuSub){ $GpuSub.Text = 'clique em "Drivers / GPU" para atualizar' }
              }
              # pontuacao rapida (estimativa) se ainda nao houve scan
              try { $hasScan = ($null -ne $script:LastScanScore -and $ScoreValue -and $ScoreValue.Text -ne '--' -and $ScoreValue.Text -ne '') } catch { $hasScan = $false }
              if(-not $hasScan){
                $qScore = 100
                if([double]$snap.RamPct -ge 90){ $qScore -= 25 } elseif([double]$snap.RamPct -ge 80){ $qScore -= 15 } elseif([double]$snap.RamPct -ge 70){ $qScore -= 8 }
                if([double]$snap.DiskFreePct -lt 10){ $qScore -= 25 } elseif([double]$snap.DiskFreePct -lt 20){ $qScore -= 15 } elseif([double]$snap.DiskFreePct -lt 30){ $qScore -= 8 }
                if([double]$snap.CpuPct -ge 90){ $qScore -= 10 } elseif([double]$snap.CpuPct -ge 80){ $qScore -= 5 }
                $qScore = [Math]::Max(0,[Math]::Min(100,$qScore))
                $qLabel = if($qScore -ge 85){'Bom'} elseif($qScore -ge 65){'Regular'} else {'Precisa de cuidado'}
                $qColor = if($qScore -ge 85){'Success'} elseif($qScore -ge 65){'Warning'} else {'Danger'}
                if($ScoreValue){ $ScoreValue.Text = [string]$qScore }
                if($ScoreBar){ $ScoreBar.Value = [double]$qScore }
                if($ScoreLabel){ $ScoreLabel.Text = $qLabel + " (estimativa rapida)"; $ScoreLabel.Foreground = (Get-Brush 'Text') }
                if($SideScore){ $SideScore.Text = "$qScore" }
                if($SideScoreLabel){ $short = if ($qScore -ge 85) { "Otimo" } elseif ($qScore -ge 70) { "Bom" } elseif ($qScore -ge 50) { "Regular" } else { "Atencao" }; $SideScoreLabel.Text = "$short / 100"; $SideScoreLabel.Foreground = (Get-Brush 'Text'); $SideScoreLabel.ToolTip = $qLabel }
              }
            } catch {}
          }
        } elseif($state.Ticks -gt 40){
          # timeout: nao bloquear a UI (nao chamar EndInvoke em handle pendente)
          try { $state.Timer.Stop() } catch {}
          try { $state.Ps.Stop() } catch {}
          try { $state.Ps.Dispose() } catch {}
          $script:MetricsBusy = $false
        }
      } catch {
        try { $state.Timer.Stop() } catch {}
        try { $state.Ps.Dispose() } catch {}
        $script:MetricsBusy = $false
      }
    })
  } catch { $script:MetricsBusy = $false }
}

# boot: primeiro scan automatico (leve, apos abrir)
try {
  $bootScan = New-Object System.Windows.Threading.DispatcherTimer
  $bootScan.Interval = [TimeSpan]::FromMilliseconds(650)
  $bootScan.Add_Tick({
    try { $bootScan.Stop() } catch {}
    try { Invoke-Scan } catch { try { Update-Dashboard | Out-Null } catch {} }
  })
  $bootScan.Start()
} catch {}

# monitoramento em tempo real (CPU/RAM/Disco/GPU) - runspace em background, nao trava UI
try {
  $script:RtTimer = New-Object System.Windows.Threading.DispatcherTimer
  $script:RtTimer.Interval = [TimeSpan]::FromSeconds(2)
  $script:RtTimer.Add_Tick({ try { Update-RealtimeMetrics } catch {} })
  $window.Add_Closed({ try { $script:RtTimer.Stop() } catch {} })
  $script:RtTimer.Start()
  # primeira atualizacao imediata + reforco rapido (feedback visual)
  try {
    if($CpuSub){ $CpuSub.Text = "lendo uso em tempo real..." }
    if($RamSub){ $RamSub.Text = "lendo..." }
    if($DiskSub){ $DiskSub.Text = "lendo..." }
  } catch {}
  try { Update-RealtimeMetrics } catch {}
  $rtKick = New-Object System.Windows.Threading.DispatcherTimer
  $rtKick.Interval = [TimeSpan]::FromMilliseconds(900)
  $rtKick.Add_Tick({ try { $rtKick.Stop() } catch {}; try { Update-RealtimeMetrics } catch {} })
  $rtKick.Start()
} catch {}

if($BtnToggleLog){
  $BtnToggleLog.Add_Click({
    try {
      $script:LogVisible = -not $script:LogVisible
      if($LogPanel){ $LogPanel.Visibility = if($script:LogVisible){ 'Visible' } else { 'Collapsed' } }
      if($LogRowDef){ $LogRowDef.Height = if($script:LogVisible){ [System.Windows.GridLength]::new(140) } else { [System.Windows.GridLength]::Auto } }
      $BtnToggleLog.Content = if($script:LogVisible){ 'Ocultar log' } else { 'Mostrar log' }
    } catch {}
  })
}

# animacao de entrada da janela
try {
  $window.Opacity = 0
  $window.Add_Loaded({
    try {
      $da = New-Object System.Windows.Media.Animation.DoubleAnimation(0,1,[System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(260)))
      $da.EasingFunction = New-Object System.Windows.Media.Animation.QuadraticEase
      $window.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $da)
      # pulse suave no logo
      $logo = $window.FindName('LogoRing')
      if($logo){
        $pulse = New-Object System.Windows.Media.Animation.DoubleAnimation(0.65,1.0,[System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1800)))
        $pulse.AutoReverse = $true
        $pulse.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
        $pulse.EasingFunction = New-Object System.Windows.Media.Animation.SineEase
        $logo.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $pulse)
      }
    } catch {}
  })
} catch {}


# -------------------- Micro-animacoes (hover suave) --------------------
try {
  $btnNames = @('NavDashboard','NavOptimize','NavRam','NavSecurity','NavStartup','NavPerformance','NavCmd','NavInternet','NavDrivers','NavAdmin',
    'BtnScanTop','BtnQuickClean','BtnFullOptimize','BtnGameMode','BtnOpenRamPage','BtnSecurityCheck',
    'BtnModeQuick','BtnModeFull','BtnModeGame','BtnModeNet','BtnCleanTemp','BtnEmptyRecycle','BtnFlushDns',
    'BtnPowerHigh','BtnPowerBalanced','BtnPowerSaver','BtnOpenPower','BtnOpenStorage',
    'BtnCreateReg','BtnApplyReg','BtnOpenRegFolder','BtnDefenderStatus','BtnDefenderScan','BtnOpenDefender','BtnOpenUpdate',
    'BtnRefreshStartup','BtnOpenTaskMgr','BtnOpenStartupSettings',
    'BtnCheckCores','BtnRefreshCores','BtnEnableAllCores','BtnResetCores','BtnOpenMsconfig','BtnOpenAdvancedBoot',
    'BtnSaveCorePlan','BtnApplyCorePlan','BtnResetCorePlan','BtnMakeAdmin','BtnCheckAdmin',
    'BtnCmdSfc','BtnCmdDism','BtnCmdTemp','BtnCmdFlushDns','BtnCmdWsreset','BtnCmdRun',
    'BtnNetOptimize','BtnNetReset','BtnNetRenew','BtnNetInfo','BtnInternetOptimize','BtnInternetReset','BtnInternetTest','BtnOpenNetSettings',
    'BtnDetectGpu','BtnOpenGpuDriver','BtnCopyGpu','BtnOpenDriverBooster','BtnOpenDriverBoosterKeys',
    'BtnAdminUnlock','BtnAdminLock','BtnToggleLog','BtnCopyLog','BtnClearLog')
  foreach($bn in $btnNames){
    $b = $window.FindName($bn)
    if($null -eq $b){ continue }
    try {
      $st = New-Object System.Windows.Media.ScaleTransform(1,1)
      $b.RenderTransform = $st
      $b.RenderTransformOrigin = [System.Windows.Point]::new(0.5,0.5)
      $b.Add_MouseEnter({
        param($s2,$e2)
        try{
          $st2=$s2.RenderTransform; if($st2 -isnot [System.Windows.Media.ScaleTransform]){return}
          $da=New-Object System.Windows.Media.Animation.DoubleAnimation(1.03,[System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(100)))
          $da.EasingFunction=New-Object System.Windows.Media.Animation.QuadraticEase
          $st2.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty,$da)
          $st2.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty,$da)
        } catch {}
      })
      $b.Add_MouseLeave({
        param($s2,$e2)
        try{
          $st2=$s2.RenderTransform; if($st2 -isnot [System.Windows.Media.ScaleTransform]){return}
          $da=New-Object System.Windows.Media.Animation.DoubleAnimation(1.0,[System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(130)))
          $da.EasingFunction=New-Object System.Windows.Media.Animation.QuadraticEase
          $st2.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty,$da)
          $st2.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty,$da)
        } catch {}
      })
      $b.Add_PreviewMouseLeftButtonDown({
        param($s2,$e2)
        try{
          $st2=$s2.RenderTransform; if($st2 -isnot [System.Windows.Media.ScaleTransform]){return}
          $da=New-Object System.Windows.Media.Animation.DoubleAnimation(0.97,[System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(60)))
          $da.AutoReverse=$true
          $st2.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty,$da)
          $st2.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty,$da)
        } catch {}
      })
    } catch {}
  }
} catch {}

# fade-in da janela
try {
  $window.Opacity = 0
  $window.Add_ContentRendered({
    try {
      $daW = New-Object System.Windows.Media.Animation.DoubleAnimation(0,1,[System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(220)))
      $daW.EasingFunction = New-Object System.Windows.Media.Animation.QuadraticEase
      $window.BeginAnimation([System.Windows.Window]::OpacityProperty, $daW)
    } catch {}
  })
} catch {}

[void]$window.ShowDialog()










































