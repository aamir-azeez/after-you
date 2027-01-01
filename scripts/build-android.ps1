[CmdletBinding()]
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Debug',
    [ValidateSet('APK', 'AAB')][string]$ExportFormat = 'APK',
    [string]$PrivateRoot = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'AfterYou-private'),
    [string]$GodotExe = '',
    [string]$JdkPath = '',
    [string]$AndroidSdk = '',
    [string]$OutputPath = '',
    [string]$FirebaseConfigPath = '',
    # The public Play Games Services project id (digits). Empty keeps Play Games off in this build.
    [string]$PlayGamesAppId = '',
    [string]$AppConfigPath = '',
    [string]$SigningKeyPath = '',
    [string]$SigningPasswordPath = '',
    [string]$SigningAlias = '',
    [string]$ExpectedSignerSha256 = '',
    [string]$BundletoolJar = '',
    [string]$PythonExe = 'python',
    # The private words of the levels: a folder of them, or the sealed file (scripts/level_words.py). With the story on no build goes without.
    [string]$WordsPath = ''
)
$ErrorActionPreference = 'Stop'
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$game = Join-Path $repo 'game'
$projectText = Get-Content -LiteralPath (Join-Path $game 'project.godot') -Raw
$exportText = Get-Content -LiteralPath (Join-Path $game 'export_presets.cfg') -Raw
$appVersion = [regex]::Match($projectText, '(?m)^config/version="([^"]+)"').Groups[1].Value
$exportVersion = [regex]::Match($exportText, '(?m)^version/name="([^"]+)"').Groups[1].Value
if ($appVersion -notmatch '^\d+\.\d+\.\d+$' -or $appVersion -ne $exportVersion) {
    throw 'Use matching major.minor.patch versions in project.godot and export_presets.cfg before building.'
}
. (Join-Path $PSScriptRoot 'android-play.ps1')
$appConfig = Get-AndroidBuildConfig -Repository $repo -ConfigPath $AppConfigPath -Configuration $Configuration -ExportFormat $ExportFormat
$releaseSource = $null
$releaseMetadata = $null
if ($Configuration -eq 'Release') {
    . (Join-Path $PSScriptRoot 'android-build-receipt.ps1')
    $releaseSource = Get-AndroidBuildSourceIdentity -Repository $repo
    $releaseMetadata = Get-AndroidBuildMetadata -Repository $repo
    if ($ExportFormat -eq 'AAB' -and $appConfig.purchase_mode -cne 'google_play') {
        throw 'Play App Bundles must use the Google Play purchase configuration.'
    }
}
$PrivateRoot = [IO.Path]::GetFullPath($PrivateRoot)
if ($PrivateRoot.StartsWith($repo + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) -or $PrivateRoot -eq $repo) {
    throw 'The signing and delivery directory must be outside the repository.'
}
. (Join-Path $PSScriptRoot 'android-artifacts.ps1')
. (Join-Path $PSScriptRoot 'android-firebase.ps1')
$firebaseExpected = Get-AndroidFirebaseResources -Repository $repo -ConfigPath $FirebaseConfigPath
if ($FirebaseConfigPath) { $FirebaseConfigPath = [IO.Path]::GetFullPath($FirebaseConfigPath) }
. (Join-Path $PSScriptRoot 'android-play-games.ps1')
$PlayGamesAppId = Get-AndroidPlayGamesAppId -AppId $PlayGamesAppId
$artifactName = "After You - $Configuration.$($ExportFormat.ToLowerInvariant())"
$output = Resolve-AndroidCandidatePath -Repository $repo -PrivateRoot $PrivateRoot -ArtifactName $artifactName -OutputPath $OutputPath -ExportFormat $ExportFormat
if ($Configuration -eq 'Release' -or $SigningKeyPath -or $SigningPasswordPath -or $SigningAlias -or $ExpectedSignerSha256) {
    Assert-AndroidReleaseSigning -Repository $repo -KeyPath $SigningKeyPath -PasswordPath $SigningPasswordPath -Alias $SigningAlias -ExpectedSha256 $ExpectedSignerSha256
}
if ($ExportFormat -eq 'AAB') { Assert-AndroidBundletool $BundletoolJar }
if (!$GodotExe) { $GodotExe = Join-Path $PrivateRoot 'toolchain/godot/Godot_v4.7.2-stable_win64_console.exe' }
if (!$JdkPath) { $JdkPath = Join-Path $PrivateRoot 'toolchain/jdk/jdk-17.0.20.1+1' }
if (!$AndroidSdk) { $AndroidSdk = Join-Path $PrivateRoot 'toolchain/android-sdk' }
foreach ($required in @($GodotExe, "$JdkPath/bin/java.exe", "$JdkPath/bin/keytool.exe", "$AndroidSdk/platform-tools/adb.exe")) {
    if (!(Test-Path -LiteralPath $required)) { throw "Required tool not found: $required" }
}
$version = (& $GodotExe --version | Select-Object -Last 1).Trim()
if (!$version.StartsWith('4.7.2.stable')) { throw 'This build is pinned to Godot 4.7.2 stable.' }
$templateDirectory = Join-Path $env:APPDATA 'Godot/export_templates/4.7.2.stable'
$templateZip = Join-Path $templateDirectory 'android_source.zip'
if (!(Test-Path -LiteralPath $templateZip)) { throw 'Install the matching Godot 4.7.2 Android export templates first.' }

$androidDirectory = Join-Path $game 'android'
$androidBuild = Join-Path $androidDirectory 'build'
New-Item -ItemType Directory -Path $androidDirectory -Force | Out-Null
[IO.File]::WriteAllText((Join-Path $androidDirectory '.gitignore'), "*`n")
if (!(Test-Path -LiteralPath "$androidBuild/build.gradle")) {
    New-Item -ItemType Directory -Path $androidBuild -Force | Out-Null
    Expand-Archive -LiteralPath $templateZip -DestinationPath $androidBuild -Force
    [IO.File]::WriteAllText((Join-Path $androidBuild '.gdignore'), '')
    [IO.File]::WriteAllText((Join-Path $androidDirectory '.build_version'), "4.7.2.stable`n")
}
if ((Get-Content -LiteralPath "$androidDirectory/.build_version" -Raw).Trim() -ne '4.7.2.stable') {
    throw 'Existing Android template belongs to another Godot version; move the generated game/android directory aside before rebuilding.'
}

# Keep native-store verification in the same Activity task, and prohibit cleartext network
# traffic. These changes are reapplied after installing a clean Godot Android template.
$manifestPath = Join-Path $androidBuild 'src/main/AndroidManifest.xml'
$manifest = New-Object Xml.XmlDocument
$manifest.PreserveWhitespace = $true
$manifest.Load($manifestPath)
$androidNamespace = 'http://schemas.android.com/apk/res/android'
$application = $manifest.SelectSingleNode('/manifest/application')
if ($null -eq $application) { throw 'Unexpected Android template: application element not found.' }
$application.SetAttribute('usesCleartextTraffic', $androidNamespace, 'false') | Out-Null
$application.SetAttribute('networkSecurityConfig', $androidNamespace, '@xml/after_you_network_security') | Out-Null
# Android backup goes only through the plugin's agent: it follows the game's file plan within
# the quota and sends nothing to the cloud unless the backup is end-to-end encrypted.
$application.SetAttribute('allowBackup', $androidNamespace, 'true') | Out-Null
$application.SetAttribute('backupAgent', $androidNamespace, 'com.aamirazeez.afteryou.nativebridge.AfterYouBackupAgent') | Out-Null
$application.SetAttribute('fullBackupOnly', $androidNamespace, 'true') | Out-Null
# Defence in depth for the agent: the plugin's rules keep out what the plan never sends
# (Android 12+ reads dataExtractionRules, older versions fullBackupContent).
$application.SetAttribute('dataExtractionRules', $androidNamespace, '@xml/after_you_backup_rules') | Out-Null
$application.SetAttribute('fullBackupContent', $androidNamespace, '@xml/after_you_full_backup_rules') | Out-Null
$activity = @($application.SelectNodes('activity')) | Where-Object { $_.GetAttribute('name', $androidNamespace) -eq '.GodotApp' }
if ($null -eq $activity) { throw 'Unexpected Android template: GodotApp Activity not found.' }
$activity.SetAttribute('launchMode', $androidNamespace, 'singleTop') | Out-Null
# Play Games starts when the game first asks (a few seconds after launch), never with the process:
# the app manifest removes the SDK's start-up provider, whatever order the libraries merge in.
$toolsNamespace = 'http://schemas.android.com/tools'
$manifest.DocumentElement.SetAttribute('xmlns:tools', $toolsNamespace) | Out-Null
$playGamesProvider = 'com.google.android.gms.games.provider.PlayGamesInitProvider'
$existingProvider = @($application.SelectNodes('provider')) | Where-Object { $_.GetAttribute('name', $androidNamespace) -eq $playGamesProvider }
if ($null -eq $existingProvider) {
    $provider = $manifest.CreateElement('provider')
    $provider.SetAttribute('name', $androidNamespace, $playGamesProvider) | Out-Null
    $provider.SetAttribute('authorities', $androidNamespace, '${applicationId}.playgamesinitprovider') | Out-Null
    $provider.SetAttribute('node', $toolsNamespace, 'remove') | Out-Null
    $application.AppendChild($provider) | Out-Null
}
$manifest.Save($manifestPath)
$networkResource = Join-Path $androidBuild 'res/xml'
New-Item -ItemType Directory -Path $networkResource -Force | Out-Null
[IO.File]::WriteAllText((Join-Path $networkResource 'after_you_network_security.xml'), '<?xml version="1.0" encoding="utf-8"?><network-security-config><base-config cleartextTrafficPermitted="false"><trust-anchors><certificates src="system" /></trust-anchors></base-config></network-security-config>')
$gradlePropertiesPath = Join-Path $androidBuild 'gradle.properties'
$gradleProperties = Get-Content -LiteralPath $gradlePropertiesPath -Raw
foreach ($setting in @(@('org.gradle.jvmargs','-Xmx2048m -Dfile.encoding=UTF-8'), @('org.gradle.daemon','false'), @('org.gradle.workers.max','2'), @('org.gradle.parallel','false'))) {
    $line = $setting[0] + '=' + $setting[1]
    $pattern = '(?m)^' + [regex]::Escape($setting[0]) + '=.*$'
    if ([regex]::IsMatch($gradleProperties, $pattern)) { $gradleProperties = [regex]::Replace($gradleProperties, $pattern, [System.Text.RegularExpressions.MatchEvaluator]{param($m) $line}) }
    else { $gradleProperties += "`n$line`n" }
}
[IO.File]::WriteAllText($gradlePropertiesPath, $gradleProperties)

. (Join-Path $PSScriptRoot 'android-optimization.ps1')
Enable-AndroidReleaseOptimization -Repository $repo -AndroidBuild $androidBuild

# SDK paths are editor preferences, never machine-specific entries in project.godot.
$editorSettings = Join-Path $env:APPDATA 'Godot/editor_settings-4.7.tres'
if (!(Test-Path -LiteralPath $editorSettings)) {
    & $GodotExe --headless --editor --path $game --quit
    if ($LASTEXITCODE -ne 0) { throw 'Godot could not initialize its editor preferences.' }
}
$settings = Get-Content -LiteralPath $editorSettings -Raw
foreach ($setting in @(@('export/android/java_sdk_path', $JdkPath), @('export/android/android_sdk_path', $AndroidSdk))) {
    $line = $setting[0] + ' = "' + $setting[1].Replace('\', '/') + '"'
    $pattern = '(?m)^' + [regex]::Escape($setting[0]) + '\s*=.*$'
    if ([regex]::IsMatch($settings, $pattern)) { $settings = [regex]::Replace($settings, $pattern, [System.Text.RegularExpressions.MatchEvaluator]{param($m) $line}) }
    else { $settings += "`n$line`n" }
}
[IO.File]::WriteAllText($editorSettings, $settings)

$signing = Join-Path $PrivateRoot 'signing'
$delivery = Join-Path $PrivateRoot 'deliverables'
New-Item -ItemType Directory -Path $signing, $delivery -Force | Out-Null
$environmentNames = @('JAVA_HOME','ANDROID_HOME','ANDROID_SDK_ROOT','AFTERYOU_KEY_PASSWORD',
    'GODOT_ANDROID_KEYSTORE_DEBUG_PATH','GODOT_ANDROID_KEYSTORE_DEBUG_USER','GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD',
    'GODOT_ANDROID_KEYSTORE_RELEASE_PATH','GODOT_ANDROID_KEYSTORE_RELEASE_USER','GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD')
$previous = @{}
foreach ($name in $environmentNames) { $previous[$name] = [Environment]::GetEnvironmentVariable($name, 'Process') }
$password = $null
$configBytes = [IO.File]::ReadAllBytes((Join-Path $game 'app_config.json'))
$exportBytes = [IO.File]::ReadAllBytes((Join-Path $game 'export_presets.cfg'))
try {
    $env:JAVA_HOME = $JdkPath
    $env:ANDROID_HOME = $AndroidSdk
    $env:ANDROID_SDK_ROOT = $AndroidSdk
    $keyPath = if ($SigningKeyPath) { $SigningKeyPath } else { Join-Path $signing 'aamirazeez-after-you-debug.keystore' }
    $passwordPath = if ($SigningPasswordPath) { $SigningPasswordPath } else { Join-Path $signing 'aamirazeez-after-you-debug.password.dpapi' }
    $alias = if ($SigningAlias) { $SigningAlias } else { 'aamirazeez-after-you-debug' }
    if ((Test-Path -LiteralPath $keyPath) -ne (Test-Path -LiteralPath $passwordPath)) {
        throw 'Signing key/password pair is incomplete. Restore the matching private backup; do not silently replace the key.'
    }
    if (!(Test-Path -LiteralPath $keyPath)) {
        if ($Configuration -eq 'Release' -or $SigningKeyPath) { throw 'The explicitly selected signing key is missing; it will not be replaced.' }
        $random = New-Object byte[] 32
        $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
        try { $rng.GetBytes($random) } finally { $rng.Dispose() }
        $password = [BitConverter]::ToString($random).Replace('-', '')
        $env:AFTERYOU_KEY_PASSWORD = $password
        & "$JdkPath/bin/keytool.exe" -genkeypair -keystore $keyPath -storetype PKCS12 -alias $alias -keyalg RSA -keysize 4096 -validity 10000 -dname 'CN=After You, O=aamirazeez' -storepass:env AFTERYOU_KEY_PASSWORD -keypass:env AFTERYOU_KEY_PASSWORD 2>&1 | ForEach-Object { Write-Output ($_.ToString().Replace($password, '[redacted]')) }
        if ($LASTEXITCODE -ne 0) { throw 'Signing key creation failed.' }
        ConvertTo-SecureString $password -AsPlainText -Force | ConvertFrom-SecureString | Set-Content -LiteralPath $passwordPath
    } else {
        $secure = (Get-Content -LiteralPath $passwordPath -Raw).Trim() | ConvertTo-SecureString
        $password = [System.Net.NetworkCredential]::new('', $secure).Password
    }
    $env:AFTERYOU_KEY_PASSWORD = $password
    if ($ExpectedSignerSha256) {
        $certificate = (& "$JdkPath/bin/keytool.exe" '-J-Duser.language=en' -list -v -keystore $keyPath -alias $alias -storepass:env AFTERYOU_KEY_PASSWORD) -join "`n"
        $digest = [regex]::Match($certificate, 'SHA256:\s*([0-9A-Fa-f:]{95})').Groups[1].Value.Replace(':', '')
        if ($LASTEXITCODE -ne 0 -or $digest -ine $ExpectedSignerSha256) { throw 'Selected signing certificate does not match ExpectedSignerSha256.' }
    }
    if ($AppConfigPath) { [IO.File]::WriteAllBytes((Join-Path $game 'app_config.json'), [IO.File]::ReadAllBytes($AppConfigPath)) }
    & $PythonExe (Join-Path $PSScriptRoot 'level_words.py') install --game $game "--from=$WordsPath"
    if ($LASTEXITCODE -ne 0) { throw 'The level words are not right for this build.' }
    if ($ExportFormat -eq 'AAB') {
        $bundleExport = $exportText.Replace('gradle_build/export_format=0', 'gradle_build/export_format=1').Replace('gradle_build/compress_native_libraries=true', 'gradle_build/compress_native_libraries=false')
        if ($bundleExport -notmatch '(?m)^gradle_build/export_format=1\s*$') { throw 'Expected Android export format setting is missing.' }
        [IO.File]::WriteAllText((Join-Path $game 'export_presets.cfg'), $bundleExport)
    }
    $prefix = 'GODOT_ANDROID_KEYSTORE_' + $Configuration.ToUpperInvariant()
    [Environment]::SetEnvironmentVariable($prefix + '_PATH', $keyPath, 'Process')
    [Environment]::SetEnvironmentVariable($prefix + '_USER', $alias, 'Process')
    [Environment]::SetEnvironmentVariable($prefix + '_PASSWORD', $password, 'Process')
    Push-Location (Join-Path $repo 'native')
    try {
        $nativeArguments = @(':plugin:packagePlugin', '--no-daemon', '--console=plain')
        if ($FirebaseConfigPath) { $nativeArguments += "-PafterYouFirebaseConfig=$FirebaseConfigPath" }
        $nativeArguments += "-PafterYouPlayGamesAppId=$PlayGamesAppId"
        & .\gradlew.bat @nativeArguments
        if ($LASTEXITCODE -ne 0) { throw 'Native plugin build failed.' }
    } finally { Pop-Location }
    foreach ($variant in @('debug', 'release')) {
        $aar = Join-Path $game "addons/after_you_android/after-you-$variant.aar"
        Assert-AndroidFirebaseAar -Path $aar -Expected $firebaseExpected
    }
    $importState = [pscustomobject]@{ ScriptError = $false }
    & $GodotExe --headless --editor --path $game --import 2>&1 | ForEach-Object {
        $line = $_.ToString().Replace($password, '[redacted]')
        if ($line -match 'SCRIPT ERROR:|Parse Error:|Failed to load script') { $importState.ScriptError = $true }
        Write-Output $line
    }
    if ($LASTEXITCODE -ne 0 -or $importState.ScriptError) { throw 'Godot project import failed.' }
    # Create a new candidate directory. Export never writes to the shared, verified APK.
    New-Item -ItemType Directory -Path ([IO.Path]::GetDirectoryName($output)) -Force | Out-Null
    if (Test-Path -LiteralPath $output) { throw 'Candidate output appeared during this build. Choose a new path.' }
    $exportMode = if ($Configuration -eq 'Debug') { '--export-debug' } else { '--export-release' }
    $mappingRoot = Join-Path $androidBuild 'build/outputs/mapping'
    $r8MappingPath = $null
    if ($Configuration -eq 'Release' -and (Test-Path -LiteralPath $mappingRoot -PathType Container)) {
        # Godot's generated application variant is named `standardRelease`, not `release`.
        # Clear only regular mapping outputs from the generated Gradle build so the receipt
        # can never accidentally capture a mapping left over from an earlier export.
        foreach ($oldMapping in Get-ChildItem -LiteralPath $mappingRoot -Filter 'mapping.txt' -File -Recurse -Force) {
            if ($oldMapping.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw 'Existing R8 mapping output is not a regular generated file.'
            }
            Remove-Item -LiteralPath $oldMapping.FullName -Force
        }
    }
    $exportState = [pscustomobject]@{ ScriptError = $false }
    & $GodotExe --headless --path $game $exportMode 'Android' $output 2>&1 | ForEach-Object {
        $line = $_.ToString().Replace($password, '[redacted]')
        if ($line -match 'SCRIPT ERROR:|Parse Error:|Failed to load script') { $exportState.ScriptError = $true }
        Write-Output $line
    }
    if ($LASTEXITCODE -ne 0 -or $exportState.ScriptError -or !(Test-Path -LiteralPath $output)) { throw 'Android export failed.' }
    if ($Configuration -eq 'Release') {
        $mappingCandidates = @(Get-ChildItem -LiteralPath $mappingRoot -Filter 'mapping.txt' -File -Recurse -Force -ErrorAction SilentlyContinue)
        if ($mappingCandidates.Count -ne 1) { throw "Release export produced $($mappingCandidates.Count) R8 mapping files; expected exactly one." }
        if ($mappingCandidates[0].Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Generated R8 mapping output is not a regular file.' }
        $r8MappingPath = $mappingCandidates[0].FullName
    }
    Assert-AndroidPackagedConfig -ArchivePath $output -Expected $appConfig
    & $PythonExe (Join-Path $PSScriptRoot 'level_words.py') verify $output --game $game
    if ($LASTEXITCODE -ne 0) { throw 'The built app does not have the level words it should.' }
    $buildTools = Get-ChildItem -LiteralPath (Join-Path $AndroidSdk 'build-tools') -Directory | Sort-Object Name -Descending | Select-Object -First 1
    $inspectionApk = $output
    if ($ExportFormat -eq 'AAB') {
        $inspectionApk = Export-AndroidBundleVerificationApk -Bundle $output -BundletoolJar $BundletoolJar -JdkPath $JdkPath -BuildTools $buildTools.FullName -KeyPath $keyPath -Alias $alias -ExpectedSha256 $ExpectedSignerSha256
        & $PythonExe (Join-Path $PSScriptRoot 'check-android-pages.py') $output
        if ($LASTEXITCODE -ne 0) { throw 'AAB native library 16 KB verification failed.' }
    }
    $signatureReport = (& (Join-Path $buildTools.FullName 'apksigner.bat') verify --verbose --print-certs $inspectionApk) -join "`n"
    if ($LASTEXITCODE -ne 0) { throw 'APK signing verification failed.' }
    $certificateDn = [regex]::Match($signatureReport, '(?m)^Signer #1 certificate DN: (.+)$').Groups[1].Value.Trim()
    if ($certificateDn -notmatch '(^|,\s*)CN=After You(,|$)' -or $certificateDn -notmatch '(^|,\s*)O=aamirazeez(,|$)') { throw 'APK certificate does not match the application publisher.' }
    if ($ExpectedSignerSha256 -and $signatureReport -notmatch ('(?im)^Signer #1 certificate SHA-256 digest: ' + [regex]::Escape($ExpectedSignerSha256) + '\s*$')) { throw 'APK signing certificate differs from the selected certificate.' }
    Assert-AndroidPackagedConfig -ArchivePath $inspectionApk -Expected $appConfig
    Write-Output $signatureReport
    $aapt = Join-Path $buildTools.FullName 'aapt.exe'
    $badging = (& $aapt dump badging $inspectionApk) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $badging -notmatch "package: name='com\.aamirazeez\.afteryou'") { throw 'Unexpected Android package identity.' }
    # Every APK meant for players (Play, or the GitHub APK) is non-debuggable;
    # only a local Debug build may be.
    if (($Configuration -eq 'Release' -or $appConfig.purchase_mode -ceq 'github') -and $badging -match 'application-debuggable') { throw 'Only a local Debug build may be debuggable.' }
    if ($Configuration -eq 'Release' -and $badging -notmatch "targetSdkVersion:'36'") { throw 'Release must target Android API 36.' }
    $manifestTree = (& $aapt dump xmltree $inspectionApk 'AndroidManifest.xml') -join "`n"
    if ($LASTEXITCODE -ne 0 -or $manifestTree -match 'android.intent.category.HOME') { throw 'APK must not register as an Android Home replacement.' }
    if ($manifestTree -notmatch 'com\.aamirazeez\.afteryou\.nativebridge\.AfterYouAndroid') { throw 'APK does not contain the expected native plugin registration.' }
    Assert-AndroidInviteLinkManifest -ManifestTree $manifestTree
    Assert-AndroidPlayGamesManifest -ManifestTree $manifestTree
    Assert-AndroidSensorLandscape -ManifestTree $manifestTree
    if ($manifestTree -notmatch 'android:usesCleartextTraffic[^\r\n]*\(type 0x12\)0x0\s') { throw 'APK cleartext network restriction was not retained.' }
    if ($manifestTree -notmatch 'android:allowBackup[^\r\n]*\(type 0x12\)0xffffffff') { throw 'APK must allow backup through its own agent.' }
    if ($manifestTree -notmatch 'android:backupAgent[^\r\n]*com\.aamirazeez\.afteryou\.nativebridge\.AfterYouBackupAgent') { throw 'APK does not name the quota-aware backup agent.' }
    if ($manifestTree -notmatch 'android:fullBackupOnly[^\r\n]*\(type 0x12\)0xffffffff') { throw 'APK backup must be full backup only.' }
    if ($manifestTree -notmatch 'android:dataExtractionRules[^\r\n]*=@0x' -or $manifestTree -notmatch 'android:fullBackupContent[^\r\n]*=@0x') { throw 'APK does not name its backup rules.' }
    # Release optimization may rename XML files; resolve the manifest's actual resource
    # reference instead of assuming the source filename survives packaging.
    $networkIdMatch = [regex]::Match($manifestTree, 'android:networkSecurityConfig[^\r\n]*=@(0x[0-9a-fA-F]+)')
    if (!$networkIdMatch.Success) { throw 'APK does not reference its network security configuration.' }
    $resources = (& $aapt dump --values resources $inspectionApk) -join "`n"
    if ($LASTEXITCODE -ne 0) { throw 'Could not inspect APK resources.' }
    Assert-AndroidFirebaseApkResources -ResourceDump $resources -Expected $firebaseExpected
    Assert-AndroidPlayGamesResource -ResourceDump $resources -Expected $PlayGamesAppId
    $networkPathPattern = '(?m)^\s+resource ' + [regex]::Escape($networkIdMatch.Groups[1].Value) + '[^\r\n]*\r?\n\s+\(string8\) "([^"\r\n]+)"'
    $networkPathMatch = [regex]::Match($resources, $networkPathPattern)
    if (!$networkPathMatch.Success) { throw 'Could not resolve APK network security resource.' }
    $networkTree = (& $aapt dump xmltree $inspectionApk $networkPathMatch.Groups[1].Value) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $networkTree -notmatch 'cleartextTrafficPermitted[^\r\n]*\(type 0x12\)0x0\s') { throw 'APK network security resource is missing its HTTPS restriction.' }
    $permissions = (& $aapt dump permissions $inspectionApk) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $permissions -notmatch "uses-permission: name='com.android.vending.BILLING'") { throw 'APK is missing the Google Play billing permission.' }
    if ($permissions -notmatch "uses-permission: name='android.permission.USE_BIOMETRIC'") { throw 'APK is missing the screen lock prompt permission.' }
    if ($permissions -match 'android.permission.(CAMERA|RECORD_AUDIO|ACCESS_FINE_LOCATION|READ_CONTACTS|WRITE_EXTERNAL_STORAGE)') { throw 'APK unexpectedly requests a protected device permission.' }
    if ($Configuration -eq 'Release') {
        & $PythonExe (Join-Path $PSScriptRoot 'check-android-pages.py') $inspectionApk
        if ($LASTEXITCODE -ne 0) { throw 'APK native library 16 KB verification failed.' }
        & (Join-Path $buildTools.FullName 'zipalign.exe') -c -P 16 4 $inspectionApk
        if ($LASTEXITCODE -ne 0) { throw 'APK 16 KB ZIP alignment verification failed.' }
    }
    $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $output).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText($output + '.sha256', "$hash  $([IO.Path]::GetFileName($output))`n")
    if ($Configuration -eq 'Release') {
        if ($releaseMetadata.package_name -cne 'com.aamirazeez.afteryou') { throw 'Release package name differs from the expected application identity.' }
        $signerMatch = [regex]::Match($signatureReport, '(?im)^Signer #1 certificate SHA-256 digest: ([0-9a-f:]+)\s*$')
        $signerSha256 = $signerMatch.Groups[1].Value.Replace(':', '').ToLowerInvariant()
        if (!$signerMatch.Success -or $signerSha256 -notmatch '^[0-9a-f]{64}$' -or $signerSha256 -ine $ExpectedSignerSha256.ToLowerInvariant()) {
            throw 'Release artifact signer could not be tied to the expected certificate.'
        }
        if (!(Test-Path -LiteralPath $r8MappingPath -PathType Leaf) -or (Get-Item -LiteralPath $r8MappingPath).Length -lt 1) {
            throw 'Release export succeeded without producing the R8 mapping file.'
        }
        $candidateMapping = Join-Path ([IO.Path]::GetDirectoryName($output)) 'mapping.txt'
        if (Test-Path -LiteralPath $candidateMapping) { throw 'Candidate mapping path already exists; refusing to replace it.' }
        Copy-Item -LiteralPath $r8MappingPath -Destination $candidateMapping
        $receiptPath = Write-AndroidReleaseBuildReceipt -ArtifactPath $output -MappingPath $candidateMapping `
            -SourceIdentity $releaseSource -BuildMetadata $releaseMetadata -PurchaseMode $appConfig.purchase_mode `
            -SignerSha256 $signerSha256
        Write-Output "R8 mapping: $candidateMapping"
        Write-Output "Artifact receipt: $receiptPath"
    }
    Write-Output "Build candidate (structural checks passed; device QA still required): $output"
    Write-Output "SHA-256: $hash"
} finally {
    try {
        [IO.File]::WriteAllBytes((Join-Path $game 'app_config.json'), $configBytes)
        [IO.File]::WriteAllBytes((Join-Path $game 'export_presets.cfg'), $exportBytes)
    } finally {
        & $PythonExe (Join-Path $PSScriptRoot 'level_words.py') remove --game $game
        $password = $null
        foreach ($name in $environmentNames) { [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process') }
    }
}
