param(
    [string]$OoliteResources = 'C:\Oolite\oolite.app\Resources',
    [string]$OutputDirectory = (Join-Path $PSScriptRoot 'export')
)

$models = Join-Path $OoliteResources 'Models'
$textures = Join-Path $OoliteResources 'Textures'
New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null

function Export-Model {
    param(
        [string]$Name,
        [string[]]$Materials,
        [switch]$ClampUv
    )

    $regions = @(
        @(0, 0, 384, 384),
        @(384, 0, 128, 128),
        @(384, 128, 128, 128),
        @(384, 256, 128, 128)
    )
    if ($Materials.Count -gt $regions.Count) {
        throw "Too many materials for the atlas: $Name"
    }

    $arguments = @(
        (Join-Path $PSScriptRoot 'export_model.py'),
        (Join-Path $models "oolite_$Name.dat"),
        '--atlas-size', '512', '512', '--tiled',
        '-o', (Join-Path $OutputDirectory "$Name.bin")
    )
    if ($ClampUv) {
        $arguments += '--clamp-uv'
    }
    for ($i = 0; $i -lt $Materials.Count; $i++) {
        $material = $Materials[$i].Split('|')
        $region = $regions[$i]
        $arguments += @('--material', $material[0], (Join-Path $textures $material[1]),
                        "$($region[0])", "$($region[1])", "$($region[2])", "$($region[3])")
        if ($material.Count -eq 3) {
            $arguments += @('--specular', $material[0], (Join-Path $textures $material[2]), '0.25')
        }
    }
    & python @arguments
    if ($LASTEXITCODE -ne 0) {
        throw "Export failed for oolite_$Name.dat (exit code $LASTEXITCODE)"
    }
}

# Entries are material name | diffuse texture | optional specular texture.
Export-Model 'adder' @('Hull|oolite_adder_diffuse.png|oolite_adder_specular.png')
Export-Model 'alloy' @('oolite_alloy_diffuse.png|oolite_alloy_diffuse.png')
Export-Model 'alt_asteroid' @('oolite_alt_asteroid_diffuse.png|oolite_alt_asteroid_diffuse.png')
Export-Model 'alt_boulder' @('oolite_alt_boulder_diffuse.png|oolite_alt_boulder_diffuse.png') -ClampUv
Export-Model 'alt_splinter' @('oolite_splinter_diffuse.png|oolite_splinter_diffuse.png')
Export-Model 'anaconda' @('Hull|oolite_anaconda_diffuse.png|oolite_anaconda_specular.png', 'Engine|oolite_anaconda_subents.png|oolite_anaconda_subents_specular.png', 'Gun|oolite_anaconda_subents.png')
Export-Model 'asp' @('Hull|oolite_asp_diffuse.png|oolite_asp_specular.png', 'Gun|oolite_asp_subents.png')
Export-Model 'asteroid' @('oolite_asteroid_diffuse.png|oolite_asteroid_diffuse.png')
Export-Model 'barrel' @('Hull|oolite_barrel_diffuse.png|oolite_barrel_specular.png')
Export-Model 'barrel2' @('Hull|oolite_barrel2_diffuse.png')
Export-Model 'boa' @('Hull|oolite_boa_diffuse.png|oolite_boa_specular.png', 'Engine|oolite_boa_subents.png|oolite_boa_subents_specular.png')
Export-Model 'boa-mk2' @('Hull|oolite_boa-mk2_diffuse.png|oolite_boa-mk2_specular.png', 'Engine|oolite_boa-mk2_subents.png|oolite_boa-mk2_subents_specular.png')
Export-Model 'boulder' @('oolite_boulder_diffuse.png|oolite_boulder_diffuse.png')
Export-Model 'buoy' @('oolite_buoy_diffuse.png|oolite_buoy_diffuse.png')
Export-Model 'buoy_subents' @('oolite_buoy_subents.png|oolite_buoy_subents.png')
Export-Model 'cobra3' @('Hull|oolite_cobra3_diffuse.png|oolite_cobra3_specular.png', 'Gun|oolite_cobra3_subents.png')
Export-Model 'cobramk1' @('Hull|oolite_cobramk1_diffuse.png|oolite_cobramk1_specular.png')
Export-Model 'constrictor' @('Hull|oolite_constrictor_diffuse.png|oolite_constrictor_specular.png', 'Engine|oolite_constrictor_subents.png|oolite_constrictor_subents_specular.png')
Export-Model 'coriolis' @('oolite_coriolis_diffuse.png|oolite_coriolis_diffuse.png|oolite_coriolis_specular.png')
Export-Model 'coriolis_dock' @('oolite_coriolis_dock_diffuse.png|oolite_coriolis_dock_diffuse.png')
Export-Model 'coriolis_faceplate' @('oolite_coriolis_faceplate_diffuse.png|oolite_coriolis_faceplate_diffuse.png|oolite_coriolis_faceplate_specular.png')
Export-Model 'coriolis_tris' @('oolite_coriolis_tris_diffuse.png|oolite_coriolis_tris_diffuse.png|oolite_coriolis_tris_specular.png')
Export-Model 'dodo' @('oolite_dodo_diffuse.png|oolite_dodo_diffuse.png|oolite_dodo_specular.png')
Export-Model 'dodo_dock' @('oolite_dodo_dock_diffuse.png|oolite_dodo_dock_diffuse.png')
Export-Model 'dodo_faceplate' @('oolite_dodo_faceplate_diffuse.png|oolite_dodo_faceplate_diffuse.png|oolite_dodo_faceplate_specular.png')
Export-Model 'escape_capsule' @('Hull|oolite_escape_capsule_diffuse.png|oolite_escape_capsule_specular.png')
Export-Model 'ferdelance' @('Hull|oolite_ferdelance_diffuse.png|oolite_ferdelance_specular.png', 'Engine|oolite_ferdelance_subents.png|oolite_ferdelance_subents_specular.png')
Export-Model 'gecko' @('Hull|oolite_gecko_diffuse.png|oolite_gecko_specular.png', 'Gun|oolite_gecko_subents.png|oolite_gecko_subents_specular.png')
Export-Model 'ico' @('oolite_ico_diffuse.png|oolite_ico_diffuse.png|oolite_ico_specular.png') -ClampUv
Export-Model 'ico_dock' @('oolite_ico_dock_diffuse.png|oolite_ico_dock_diffuse.png')
Export-Model 'ico_hull' @('oolite_ico_hull_diffuse.png|oolite_ico_hull_diffuse.png|oolite_ico_hull_specular.png')
Export-Model 'krait' @('Hull|oolite_krait_diffuse.png|oolite_krait_specular.png')
Export-Model 'mamba' @('Hull|oolite_mamba_diffuse.png|oolite_mamba_specular.png', 'Gun|oolite_mamba_subents.png')
Export-Model 'missile' @('Hull|oolite_missile_diffuse.png')
Export-Model 'missile_hardhead' @('Hull|oolite_missile_hardhead_diffuse.png')
Export-Model 'moray' @('Hull|oolite_moray_diffuse.png|oolite_moray_specular.png', 'Engine|oolite_moray_subents.png')
Export-Model 'python' @('Hull|oolite_python_diffuse.png|oolite_python_specular.png', 'Engine|oolite_python_subents.png', 'Gun|oolite_python_subents.png')
Export-Model 'python_trader' @('Hull|oolite_python_diffuse_trader.png|oolite_python_specular_trader.png', 'Engines|oolite_python_subents_trader.png|oolite_python_subents_specular_trader.png')
Export-Model 'rock_hermit' @('oolite_rock_hermit_diffuse.png|oolite_rock_hermit_diffuse.png|oolite_rock_hermit_specular.png')
Export-Model 'rock_hermit_dock' @('oolite_rock_hermit_dock_diffuse.png|oolite_rock_hermit_dock_diffuse.png|oolite_rock_hermit_dock_specular.png')
Export-Model 'rock_hermit_pipes' @('oolite_rock_hermit_pipes_diffuse.png|oolite_rock_hermit_pipes_diffuse.png|oolite_rock_hermit_pipes_specular.png')
Export-Model 'rock_hermit_rock' @('oolite_rock_hermit_rock_diffuse.png|oolite_rock_hermit_rock_diffuse.png')
Export-Model 'rock_hermit_tunnel_extras' @('oolite_rock_hermit_tunnel_extras_diffuse.png|oolite_rock_hermit_tunnel_extras_diffuse.png|oolite_rock_hermit_tunnel_extras_specular.png')
Export-Model 'shuttle' @('Hull|oolite_shuttle_diffuse.png|oolite_shuttle_specular.png')
Export-Model 'sidewinder' @('Hull|oolite_sidewinder_diffuse.png|oolite_sidewinder_specular.png') -ClampUv
Export-Model 'sidewinder_escort' @('Hull|oolite_sidewinder_diffuse_escort.png|oolite_sidewinder_specular_escort.png')
Export-Model 'splinter' @('oolite_splinter_diffuse.png|oolite_splinter_diffuse.png')
Export-Model 'thargoid' @('Hull|oolite_thargoid_diffuse.png|oolite_thargoid_specular.png')
Export-Model 'thargon' @('Hull|oolite_thargon_diffuse.png|oolite_thargon_specular.png')
Export-Model 'transporter' @('Hull|oolite_transporter_diffuse.png|oolite_transporter_specular.png')
Export-Model 'viper' @('Hull|oolite_viper_diffuse.png', 'Engine|oolite_viper_diffuse.png')
Export-Model 'viper_interceptor' @('Hull|oolite_viper_interceptor_diffuse.png', 'Engine|oolite_viper_interceptor_diffuse.png')
Export-Model 'worm' @('Hull|oolite_worm_diffuse.png|oolite_worm_specular.png')
