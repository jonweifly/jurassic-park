shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D buildable_map : filter_nearest, repeat_disable;
uniform sampler2D usage_map : filter_linear, repeat_disable;
uniform sampler2D water_levels : filter_nearest, repeat_disable;
uniform sampler2D continuous_water_levels : filter_linear, repeat_disable;
uniform bool has_continuous_water = false;
uniform bool island_biomes = false;
uniform sampler2D biome_distance : filter_linear, repeat_disable;
uniform sampler2D soil_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// 4m colour/height tiles, blended at two orientations to suppress repetition.
uniform sampler2D turf_surface : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_surface : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_surface : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_surface : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wetness = 0.0;
uniform float rain_power = 0.0;
uniform float weather_clock = 0.0;
uniform bool build_preview = false;
uniform vec3 builder_position;
#include "res://shaders/rain_ripples.gdshaderinc"
varying vec3 terrain_position;
varying vec3 terrain_normal;
float hash(vec2 p) { vec3 q=fract(vec3(p.x,p.y,p.x)*0.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z); }
float noise(vec2 p) { vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.0-2.0*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y); }
void vertex() { terrain_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;terrain_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL); }
vec4 surface_sample(sampler2D tex, vec2 uv, float patch) {
 vec4 a=texture(tex,uv);
 vec4 b=texture(tex,mat2(vec2(.8,.6),vec2(-.6,.8))*uv+vec2(.37,.71));
 // Narrow patch transitions retain individual blades/pebbles instead of
 // double-exposing two rotated textures across most of the clearing.
 return mix(a,b,smoothstep(.44,.56,patch));
}
void fragment() {
 vec3 original=COLOR.rgb;
 float saturation=max(original.r,max(original.g,original.b))-min(original.r,min(original.g,original.b));
	float grass=smoothstep(0.025,0.13,original.g-original.b);
 float snow=smoothstep(0.60,0.78,max(original.r,max(original.g,original.b)))*(1.0-smoothstep(0.08,0.20,saturation));
 float slope=1.0-clamp(terrain_normal.y,0.0,1.0);
 float rock=smoothstep(0.045,0.30,slope);
 vec4 fine=texture(detail_map,terrain_position.xz*0.36);
 vec4 mid=texture(detail_map,terrain_position.xz*0.105+vec2(0.32));
 float broad=noise(terrain_position.xz*0.22);
	float macro=noise(terrain_position.xz*0.052+vec2(13.7,4.1));
	float micro=noise(terrain_position.xz*1.35+vec2(2.4,9.2));
 vec3 earth=mix(original,vec3(dot(original,vec3(0.3,0.5,0.2))),0.12);
 earth=mix(earth,earth*vec3(0.71,0.86,0.70),grass);
 earth=mix(earth,vec3(0.27,0.29,0.245),rock*(1.0-snow)*0.68);
 earth=mix(earth,vec3(0.37,0.44,0.46),snow);
 float detail=mix(fine.r,fine.g,grass);
 detail=mix(detail,fine.b,rock);
 float litter=smoothstep(0.52,0.74,mid.a)*(1.0-rock)*(1.0-snow);
 earth=mix(earth,earth*vec3(0.83,0.76,0.65),litter*.34);
	 earth*=0.84+broad*.12+(macro-.5)*.16+(detail-.5)*.24+(mid.r-.5)*.16;
	// Break up the broad green field without introducing a visible tiled mask.
	// The cool/warm balance follows the existing terrain palette and stays
	// subtle enough to preserve tactical readability at the default zoom.
	 vec3 ground_variation=mix(vec3(.90,.97,.83),vec3(1.08,.98,.78),smoothstep(.27,.76,macro));
	 earth*=ground_variation*(.965+micro*.07);
 // Camp soil and a leaf-covered forest floor give use and ecology a visible
 // footprint. The masks follow actual structures/trees, never alter navigation.
 vec3 usage=texture(usage_map,terrain_position.xz/256.0+vec2(.5)).rgb;
 float breakup=noise(terrain_position.xz*1.7);
 float camp=smoothstep(.12,.80,usage.r+(breakup-.5)*.20)*(1.0-snow);
 float floor_blend=smoothstep(.10,.82,usage.g)*(1.0-snow)*(1.0-rock);
 vec3 soil=texture(soil_map,terrain_position.xz*.31).rgb;
 vec3 forest=texture(forest_map,terrain_position.xz*.26).rgb;
 // Keep texture luminance in balance with the existing terrain palette.
 earth=mix(earth,forest*.90,floor_blend*.68);
 earth=mix(earth,soil*.82,camp*.78);
 earth*=.94+noise(terrain_position.xz*.075)*.12;
 // The open clearing receives a full grass-and-earth surface too, not just
 // tiny colour grain. Usage masks expose worn soil and fallen leaves naturally.
 // Keep larger leaves/blades readable at the tactical camera distance.
 vec2 surface_uv=terrain_position.xz*.25;
 float patch=noise(terrain_position.xz*.14);
 vec4 turf=surface_sample(turf_surface,surface_uv,patch);
 vec4 dirt=surface_sample(soil_surface,surface_uv,patch);
 vec4 leaves=surface_sample(litter_surface,surface_uv,patch);
 // Project along each axis so neither flat rocks nor steep cliffs smear.
 vec3 rock_weights=pow(abs(terrain_normal),vec3(4.0));
 rock_weights/=max(dot(rock_weights,vec3(1.0)),.001);
 vec4 stone=texture(rock_surface,terrain_position.zy*.25)*rock_weights.x
           +texture(rock_surface,terrain_position.xz*.25)*rock_weights.y
           +texture(rock_surface,terrain_position.xy*.25)*rock_weights.z;
 float grass_patches=smoothstep(.34,.65,noise(terrain_position.xz*.63)+noise(terrain_position.xz*1.8)*.16);
 float bare=clamp((1.0-grass)*.65+camp*.82+(1.0-grass_patches)*.42,0.0,1.0);
 // Expose a granular bed and a damp bank at the actual lake elevation.
 float lake_level=texture(water_levels,terrain_position.xz/256.0+vec2(.5)).r;
 if (has_continuous_water) lake_level=texture(continuous_water_levels,(terrain_position.xz+vec2(128.5))/257.0).r;
 float bank=(1.0-smoothstep(.05,.48,terrain_position.y-lake_level+(breakup-.5)*.10))*step(-90.0,lake_level);
 bare=max(bare,bank);
 vec4 surface=mix(turf,dirt,clamp(bare,0.0,1.0));
 surface=mix(surface,leaves,floor_blend*(1.0-camp)*.90);
 surface=mix(surface,stone,rock*.88);
 vec3 sand=mix(vec3(.32,.27,.16),vec3(.58,.49,.30),clamp(dirt.r*1.2+fine.b*.18,0.0,1.0));
 surface.rgb=mix(surface.rgb,sand,bank*.85);
 // Exposed meadow, shaded forest and compacted camp soil have distinct
 // values even at low quality where the directional shadow atlas is off.
 float meadow=(1.0-camp)*(1.0-floor_blend)*(1.0-bank)*(1.0-rock);
 vec3 tint=mix(vec3(.84,1.05,.98),vec3(1.13,1.10,.84),smoothstep(.17,.80,broad));
 tint=mix(tint,vec3(1.18,1.01,.88),camp);
 tint=mix(tint,vec3(.83,.97,1.03),rock);
 tint=mix(tint,vec3(1.07,1.03,.99),bank);
 // Large readable colour masses retain the hill silhouette at an RTS camera
 // distance; the fine texture must not flatten every face into the same grain.
 earth=mix(earth,surface.rgb*tint*(.84+macro*.32),(1.0-snow)*.91);
 // Reuse the live tree mask and existing noise bands. Gaps brighten the
 // forest fringe, while a harvested tree immediately reveals the meadow.
 float gap=smoothstep(.36,.72,broad*.52+micro*.29+mid.r*.19);
 float canopy=floor_blend*(1.0-camp)*(1.0-bank);
 earth*=mix(vec3(1.0),mix(vec3(.61,.77,.81),vec3(.97,1.01,.90),gap),canopy);
 earth*=1.0+meadow*(.035+.13*gap)*(1.0-snow);
 // Water leaves a narrow dark trace above the actual shore.
 earth*=1.0-.16*bank*(1.0-smoothstep(.0,.21,abs(terrain_position.y-lake_level)));
 float hollow=smoothstep(.54,.86,usage.b);
 float ridge=1.0-smoothstep(.20,.47,usage.b);
 vec3 face_tint=mix(vec3(.79,.83,.87),vec3(1.04,1.03,.94),smoothstep(.50,.98,terrain_normal.y));
 earth*=face_tint*(1.0-hollow*.22+ridge*.105);
 // Broad stone seams wrap over real banks instead of using a flat top-down decal.
 float strata=sin(terrain_position.y*5.4+noise(terrain_position.xz*.4)*1.7);
 earth*=1.0-rock*(1.0-snow)*smoothstep(.48,.91,strata)*.085;
 if (island_biomes) {
  // Distances describe the nearest actual water, including bends and small coves.
  vec2 banks=texture(biome_distance,terrain_position.xz/256.0+vec2(.5)).rg*20.0;
  float above=terrain_position.y-lake_level;
  float fringe=(macro-.5)*3.0+(broad-.5)*1.7+(micro-.5)*.53;
  float bare_edge=(1.0-camp)*(1.0-rock*.83)*(1.0-floor_blend*.72);
  float beach=(1.0-smoothstep(3.0,8.7,banks.r+fringe))*bare_edge;
  float bank_soil=(1.0-smoothstep(1.0,5.0,banks.g+fringe*.62))*bare_edge;
  float tide=smoothstep(.06,.73,above+(broad-.5)*.19);
  vec3 shells=mix(vec3(.37,.265,.145),vec3(.70,.54,.32),tide);
  shells*=.80+.25*dirt.r+.18*fine.r+.14*mid.b;
  float swash=sin(above*26.0+mid.r*1.9+micro*.8)*.035*(1.0-tide);
  earth=mix(earth,shells+swash,beach*.95);
  vec3 silt=mix(vec3(.105,.115,.065),vec3(.31,.24,.115),dirt.r+macro*.21);
  vec3 gravel=mix(silt,stone.rgb*vec3(.73,.92,.86),smoothstep(.38,.62,patch)*.56);
  earth=mix(earth,gravel,bank_soil*.84);
  float moss=(1.0-smoothstep(2.0,10.0,banks.g+fringe))*(1.0-bank_soil)*bare_edge;
  earth=mix(earth,earth*vec3(.55,.99,.79)+vec3(.012,.04,.022),moss);
  // Readable patches of warm sunlit grass, shaded moss and broken rock shelves.
  earth*=mix(vec3(1.0),vec3(.77,1.05,1.06),canopy);
  float clear_grass=meadow*(1.0-beach)*(1.0-bank_soil);
  float fresh=smoothstep(.22,.83,macro*.58+patch*.31+mid.r*.21);
  earth*=mix(vec3(1.0),mix(vec3(.63,.93,1.18),vec3(1.18,1.07,.82),fresh),clear_grass);
  earth*=mix(vec3(.79,.94,.93),vec3(1.14,1.06,.84),smoothstep(.29,.69,macro+.13*(patch-.5)));
  float seam=smoothstep(.38,.79,sin(terrain_position.y*6.5+patch*1.7));
  earth=mix(earth,stone.rgb*mix(vec3(.54,.64,.65),vec3(.98,.98,.84),seam),rock*.63);
 }
 // Height-derived micro normal: low amplitude, mip-filtered; no distance shimmer.
 float relief_fade=1.0-smoothstep(.045,.20,length(fwidth(terrain_position.xz)));
 float h=(detail*.003+surface.a*.065*(1.0-snow))*relief_fade;
 vec3 q1=dFdx(VERTEX),q2=dFdy(VERTEX);
 vec3 n=normalize(NORMAL);
 vec3 r1=cross(q2,n),r2=cross(n,q1);
 float determinant=dot(q1,r1);
 vec3 gradient=sign(determinant)*(dFdx(h)*r1+dFdy(h)*r2);
 NORMAL=normalize(abs(determinant)*n-gradient);
	float low_spots=1.0-smoothstep(.38,.65,surface.a);
	float wet_stain=wetness*(1.0-snow)*(0.25+low_spots*.75);
	earth=mix(earth,earth*vec3(.72,.87,.95),wet_stain*.45);
	earth*=1.0-wetness*(1.0-snow)*0.10;
	// Standing water fills the detail map's low spots and real hollows on flat,
	// open ground, grows and dries with wetness, and rain rings its surface.
	// Pools are metre-scale and favour trodden soil; thick turf mostly just darkens.
	float level_ground=smoothstep(.95,.988,terrain_normal.y)*(1.0-snow)*(1.0-rock)*(1.0-floor_blend*.7);
	float trodden=clamp(bare*1.15+camp*.5,0.0,1.0);
	float pool_mask=noise(terrain_position.xz*.43+vec2(5.3,1.7))*.52+noise(terrain_position.xz*1.15+vec2(1.3,7.9))*.13+low_spots*.16+hollow*.28+trodden*.24;
	float pool_level=mix(.97,.725,smoothstep(.30,.95,wetness));
	float soaked=level_ground*step(.08,wetness);
	float margin=smoothstep(pool_level-.07,pool_level,pool_mask)*soaked;
	float puddle=smoothstep(pool_level,pool_level+.025,pool_mask)*soaked;
	vec3 drops=vec3(0.0);
	if (puddle>.002 && rain_power>.02) drops=rain_ripples(terrain_position.xz*1.3,weather_clock*1.45,.22+.5*rain_power)*relief_fade;
	// Dark soaked rim, then a still surface that mirrors the grey sky.
	earth=mix(earth,earth*.58,margin*.55);
	earth=mix(earth,mix(earth*.35,vec3(.25,.31,.33),.62),puddle*.9);
	earth+=vec3(.14,.16,.17)*drops.z*puddle*rain_power;
	NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(-drops.x*.32,1.0,-drops.y*.32,0.0)).xyz,puddle));
 ALBEDO=earth;
 AO=1.0-hollow*.23-canopy*.12;
 float material_roughness=mix(.94,.81,rock);
 material_roughness=mix(material_roughness,.87,floor_blend*(1.0-camp));
 material_roughness=clamp(material_roughness+(surface.a-.5)*.10,.76,.98);
 ROUGHNESS=mix(mix(material_roughness,.48,wetness*(.25+low_spots*.65)*(1.0-grass*.3)),.07,puddle);
	SPECULAR=mix(mix(.18,.28,wetness),.5,puddle);
 if (build_preview && distance(terrain_position.xz,builder_position.xz)<12.0) {
  float allowed=texture(buildable_map,terrain_position.xz/256.0+vec2(0.5)).r;
  float stripe=step(0.78,fract((terrain_position.x+terrain_position.z)*2.0));
  ALBEDO=mix(ALBEDO,vec3(0.42,0.18,0.055),(1.0-allowed)*stripe*.42);
 }
}
