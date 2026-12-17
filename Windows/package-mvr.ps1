param(
    [Parameter(Mandatory)][string]$EngineDirectory,
    [string]$Content = "$PSScriptRoot/../../qbj3",
    [string]$Destination = "$PSScriptRoot/../../../Builds/Q-MVR"
)
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot
foreach ($folder in "id1","qbj3","mvr/progs") {
    New-Item -ItemType Directory -Force "$Destination/$folder" | Out-Null
}
Copy-Item "$EngineDirectory/ironwail.exe","$EngineDirectory/*.dll","$repo/Quake/ironwail.pak","$PSScriptRoot/MonolithVR.bat","$PSScriptRoot/README.md","$repo/LICENSE.txt" $Destination
# Use the runtime paired with the bundled x64 import library, even for older engine builds.
Copy-Item "$PSScriptRoot/curl/lib/x64/libcurl.dll","$PSScriptRoot/zlib/x64/zlib1.dll","$repo/Quake/vr/external/steamaudio/lib/windows-x64/phonon.dll" $Destination -Force
foreach ($folder in "gfx","maps","music","particles","progs","sound","textures","docs") {
    Copy-Item "$Content/$folder" "$Destination/qbj3" -Recurse -Force
}
Copy-Item "$Content/gfx.wad","$Content/qbj3_readme.txt" "$Destination/qbj3"
Copy-Item "$repo/mvr/progs.dat","$repo/mvr/csprogs.dat","$repo/mvr/quake.rc" "$Destination/mvr"
# MVR runs Monolith gameplay even when no campaign content is mounted.
$devkit = "$PSScriptRoot/../../monolith_devkit"
foreach ($folder in "progs","sound","gfx") {
    Copy-Item "$devkit/$folder" "$Destination/mvr" -Recurse -Force
}
# Limbo uses the blood sky and music track 31 even before QBJ3 is mounted.
Copy-Item "$Content/gfx/env/blood_*.tga" "$Destination/mvr/gfx/env"
New-Item -ItemType Directory -Force "$Destination/mvr/music" | Out-Null
Copy-Item "$Content/music/track31.mp3" "$Destination/mvr/music"
Copy-Item "$devkit/gfx.wad" "$Destination/mvr"
New-Item -ItemType Directory -Force "$Destination/mvr/maps" | Out-Null
$hub = "$PSScriptRoot/../../../Maps"
if (!(Test-Path "$hub/mvr_start.bsp")) { $hub = "$repo/mvr/maps" }
Copy-Item "$devkit/maps/b_*.bsp","$hub/mvr_start.bsp" "$Destination/mvr/maps"
if (Test-Path "$hub/mvr_start.lit") {
    Copy-Item "$hub/mvr_start.lit" "$Destination/mvr/maps"
}
Copy-Item "$repo/mvr/progs/v_mvrinvoker.mdl","$repo/mvr/progs/v_mvrwrench.mdl","$repo/mvr/progs/v_trenchmace.mdl","$repo/mvr/progs/v_trenchmace.md3","$repo/mvr/progs/v_trenchmace.md3_0.skin","$repo/mvr/progs/v_greatsword.mdl","$repo/mvr/progs/v_greatsword.md3","$repo/mvr/progs/v_greatsword.md3_0.skin","$repo/mvr/progs/v_trenchgun.mdl","$repo/mvr/progs/v_plasmatrench.mdl","$repo/mvr/progs/v_quadlauncher.mdl","$repo/mvr/progs/v_mvrgren.mdl","$repo/mvr/progs/mvr_canister.mdl","$repo/mvr/progs/v_mvrmmml.mdl","$repo/mvr/progs/mvr_mmmlrack.mdl","$repo/mvr/progs/v_mvrflak.mdl","$repo/mvr/progs/mvr_flakshell.mdl","$repo/mvr/progs/v_mvrnail.mdl","$repo/mvr/progs/mvr_nailmag.mdl","$repo/mvr/progs/v_mvrrebar.mdl","$repo/mvr/progs/mvr_rebarbundle.mdl" "$Destination/mvr/progs"
Copy-Item "$repo/mvr/progs/enf_spiker.mdl","$repo/mvr/progs/v_spiker.mdl*","$repo/mvr/progs/spikermag.mdl*" "$Destination/mvr/progs" -Force
Copy-Item "$repo/mvr/progs/v_plasmatrench.mdl_0*.png","$repo/mvr/progs/plasmatrench_mag.mdl_0*.png" "$Destination/mvr/progs" -Force
Copy-Item "$repo/mvr/progs/*_qbj_corpse.*" "$Destination/mvr/progs" -Force
python "$repo/Misc/rover_body.py" "$Content/progs/player_qbj.mdl" "$Destination/mvr/progs/rover_body.mdl"
if ($LASTEXITCODE) { throw "Rover model generation failed" }

# The tracked Rover body and both articulated hands share QuakeVR's bind poses.
foreach ($pattern in "vrbody.mdl","vrbody.md5*","rover_vr_*.tga","hand.mdl","hand_base.mdl","hand_rig*","finger_*.mdl") {
    Copy-Item "$repo/mvr/progs/$pattern" "$Destination/mvr/progs" -Force
}
Copy-Item "$repo/mvr/progs/legholster.mdl","$repo/mvr/progs/legholster.mdl_0_norm.png" "$Destination/mvr/progs" -Force
Copy-Item "$repo/mvr/progs/vrgadget*.mdl","$repo/mvr/progs/vrgadget*.mdl_0_norm.png" "$Destination/mvr/progs" -Force
python "$repo/Misc/monolith_weapon_scale.py" "$Destination/mvr/progs"
if ($LASTEXITCODE) { throw "Weapon scale calibration failed" }
New-Item -ItemType Directory -Force "$Destination/mvr/sound/vr" | Out-Null
Copy-Item "$repo/mvr/sound/vr/bolt_pull.wav","$repo/mvr/sound/vr/bolt_release.wav","$repo/mvr/sound/vr/reload_mag_in.wav" "$Destination/mvr/sound/vr" -Force
New-Item -ItemType Directory -Force "$Destination/mvr/sound/vr/phys" | Out-Null
Copy-Item "$repo/mvr/sound/vr/phys/grab_metal1.wav" "$Destination/mvr/sound/vr/phys" -Force
Copy-Item "$repo/mvr/progs/trenchgun_mag.mdl","$repo/mvr/progs/plasmatrench_mag.mdl" "$Destination/mvr/progs" -Force
