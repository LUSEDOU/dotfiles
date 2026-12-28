param (
    [Parameter(Mandatory=$true, Position=0)]
    [string]$SourcePath,

    [Parameter(Mandatory=$true, Position=1)]
    [string]$DestinationPath
)

# Get absolute path and check if it's a file or directory
$SourceItem = Get-Item $SourcePath
$DestParent = Split-Path $DestinationPath

# 1. Ensure the parent directory of the destination exists
if (!(Test-Path $DestParent)) {
    New-Item -ItemType Directory -Path $DestParent -Force | Out-Null
}

# 2. Remove existing file/folder/link at the destination
if (Test-Path $DestinationPath) {
    Remove-Item $DestinationPath -Recurse -Force
}

# 3. Determine link type and create it
if ($SourceItem.PSIsContainer) {
    # It's a folder, use a Junction (No Admin needed)
    New-Item -ItemType Junction -Path $DestinationPath -Target $SourceItem.FullName
} else {
    # It's a file, use a SymbolicLink (Requires Admin or Dev Mode)
    New-Item -ItemType SymbolicLink -Path $DestinationPath -Target $SourceItem.FullName
}
