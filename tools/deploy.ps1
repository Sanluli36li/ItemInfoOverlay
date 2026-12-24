# 把工作区的插件内容部署到指定客户端的 Interface\AddOns\ItemInfoOverlay
#
# 用法:
#   .\tools\deploy.ps1 -Destination "D:\Games\Battle.net\World of Warcraft\_classic_\Interface\AddOns"
#   .\tools\deploy.ps1 -Destination "...\_retail_\Interface\AddOns" -LibSource "...\_classic_\Interface\AddOns\ItemInfoOverlay\Libs"
#
# 逐项复制, 不用 "一个源多个目标" 的写法: 之前就是把版本目录里的文件误覆盖到根目录过

param(
    [Parameter(Mandatory = $true)][string]$Destination,
    [string]$LibSource
)

$source = Split-Path -Parent $PSScriptRoot
$target = Join-Path $Destination "ItemInfoOverlay"

$exclude = @('.git', '.github', '.vscode', 'tools', 'Libs', '.pkgmeta', '.gitignore', '.gitattributes', 'LICENSE', 'README.md', 'README-zhCN.md')

if (-not (Test-Path $target)) {
    New-Item -ItemType Directory -Path $target -Force | Out-Null
}

Get-ChildItem -LiteralPath $source -Force |
    Where-Object { $exclude -notcontains $_.Name } |
    ForEach-Object {
        if ($_.PSIsContainer) {
            Copy-Item -LiteralPath $_.FullName -Destination $target -Recurse -Force
        } else {
            Copy-Item -LiteralPath $_.FullName -Destination $target -Force
        }
    }

# Libs 是外部库, 目标没有时才从其它客户端补一份, 避免把正式服的库覆盖到怀旧服
if ($LibSource -and -not (Test-Path (Join-Path $target 'Libs'))) {
    Copy-Item -LiteralPath $LibSource -Destination $target -Recurse -Force
}

Write-Output "deployed to $target"
