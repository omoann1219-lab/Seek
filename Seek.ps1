Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

[System.Windows.Forms.Application]::EnableVisualStyles()

# Thai text stored as Unicode code points so the file stays pure ASCII (no encoding problems)
$text = -join ([char[]](0x0E08,0x0E30,0x0E21,0x0E32,0x0E01,0x0E4A,0x0E2D,0x0E1B,0x0E01,0x0E39,0x0E2B,0x0E32,0x0E1E,0x0E48,0x0E2D,0x0E21,0x0E36,0x0E07,0x0E2B,0x0E23,0x0E2D,0x0E44,0x0E2D,0x0E04,0x0E27,0x0E32,0x0E22))

$form = New-Object System.Windows.Forms.Form
$form.Text = ""
$form.WindowState = 'Maximized'
$form.BackColor = [System.Drawing.Color]::White
$form.TopMost = $true

$label = New-Object System.Windows.Forms.Label
$label.Text = $text
$label.Dock = 'Fill'
$label.TextAlign = 'MiddleCenter'
$label.ForeColor = [System.Drawing.Color]::Blue
$label.Font = New-Object System.Drawing.Font("Leelawadee UI", 72, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($label)

[void]$form.ShowDialog()
