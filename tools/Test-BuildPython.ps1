[CmdletBinding()]
param(
    [string] $BuildScript = ''
)

# NS25 regression oracle for the build icon-tooling Python fallback: a
# python-only host (no py launcher) returns a single-element command array and
# must invoke `<python> <script> ...`, never `<python> <python> <script> ...`.
$ErrorActionPreference = 'Stop'
if (-not $BuildScript) { $BuildScript = Join-Path $PSScriptRoot 'Build-Desktop.ps1' }
if (-not (Test-Path -LiteralPath $BuildScript -PathType Leaf)) { throw "Missing build script: $BuildScript" }

$tokens = $null
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($BuildScript, [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count -gt 0) {
    Write-Output "FAIL: Build-Desktop.ps1 does not parse ($($parseErrors.Count) error(s))."
    Write-Output 'FAILURES: 1'
    exit 1
}
$wanted = @('Get-BzmagWorkingPython', 'Get-BzmagPythonArgs')
foreach ($name in $wanted) {
    $fn = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)) | Select-Object -First 1
    if ($null -eq $fn) {
        Write-Output "FAIL: Build-Desktop.ps1 has no $name function."
        Write-Output 'FAILURES: 1'
        exit 1
    }
    Invoke-Expression $fn.Extent.Text
}

$script:assertions = 0
$script:failures = 0
function Assert-Args([string] $Label, [string[]] $Got, [string] $Expected) {
    $script:assertions++
    $actual = ($Got -join '|')
    if ($actual -ne $Expected) {
        $script:failures++
        Write-Output "FAIL: $Label -> got '$actual', expected '$Expected'"
    } else {
        Write-Output "PASS: $Label -> '$actual'"
    }
}

$single = @(Get-BzmagPythonArgs @('C:\Python311\python.exe') @('tools/Set-ExeIcon.py', 'stage.exe', 'icon.ico'))
Assert-Args 'python-only command does not prepend interpreter path' $single 'tools/Set-ExeIcon.py|stage.exe|icon.ico'

$launcher = @(Get-BzmagPythonArgs @('C:\Windows\py.exe', '-3.11') @('tools/Set-ExeIcon.py', 'stage.exe', 'icon.ico'))
Assert-Args 'py launcher keeps version prefix before script' $launcher '-3.11|tools/Set-ExeIcon.py|stage.exe|icon.ico'

$verify = @(Get-BzmagPythonArgs @('C:\Python311\python.exe') @('tools/Verify-ExeIcon.py', 'stage.exe', 'icon.ico'))
Assert-Args 'python-only verify invocation' $verify 'tools/Verify-ExeIcon.py|stage.exe|icon.ico'

if ($script:failures -gt 0) {
    Write-Output "FAIL: build python fallback ($($script:assertions) assertions, $($script:failures) failed)"
    Write-Output 'FAILURES: 1'
    exit 1
}
Write-Output "PASS: build python fallback ($($script:assertions) assertions: single python path is not passed as script argument)"
Write-Output 'FAILURES: 0'
exit 0
