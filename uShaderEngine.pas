unit uShaderEngine;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, SyncObjs, Math, GL, GLExt;

type
  TShaderTextureData = record
    Width: Integer;
    Height: Integer;
    RGB: TBytes;
  end;
  TShaderTextureArray = array of TShaderTextureData;

procedure InitShaderEngine(AWidth, AHeight: Integer; const AShaderDir: string = '');
procedure UpdateShaderViewport(AWidth, AHeight: Integer);
procedure SelectActiveShader(const AName: string);
procedure DrainShaderEngineLogs(Target: TStrings);
procedure UploadTextureDataAForOutput(AOutIdx: Integer; const ATex: TShaderTextureData);
procedure UploadTextureDataBForOutput(AOutIdx: Integer; const ATex: TShaderTextureData);
procedure PromoteTextureBToAForOutput(AOutIdx: Integer);
procedure PromoteAllTexturesBToA;
procedure ReleaseUnusedTransitionTextures;
function HasTextureAForOutput(AOutIdx: Integer): Boolean;
procedure RenderStaticWallpaperForOutput(AOutIdx: Integer);
procedure RenderWallpaperFrameForOutput(AOutIdx: Integer; AProgress, ATimeSec: Single);
procedure UploadTextureDataA(const ATex: TShaderTextureData);
procedure UploadTextureDataB(const ATex: TShaderTextureData);
procedure PromoteTextureBToA;
function HasTextureA: Boolean;
procedure RenderStaticWallpaper;
procedure RenderWallpaperFrame(AProgress, ATimeSec: Single);
procedure ShutdownShaderEngine;

implementation

const
  EMBED_VERT_SRC =
    '#version 330 core' + #10 +
    'layout (location = 0) in vec2 a_pos;' + #10 +
    'out vec2 v_uv;' + #10 +
    'void main() {' + #10 +
    '  v_uv = a_pos * 0.5 + 0.5;' + #10 +
    '  v_uv.y = 1.0 - v_uv.y;' + #10 +
    '  gl_Position = vec4(a_pos, 0.0, 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_FADE_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  vec3 colA = texture(u_texA, coverUv(v_uv, u_res, u_texResA)).rgb;' + #10 +
    '  vec3 colB = texture(u_texB, coverUv(v_uv, u_res, u_texResB)).rgb;' + #10 +
    '  float t = smoothstep(0.0, 1.0, u_progress);' + #10 +
    '  fragColor = vec4(mix(colA, colB, t), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_WIPE_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  vec3 colA = texture(u_texA, coverUv(v_uv, u_res, u_texResA)).rgb;' + #10 +
    '  vec3 colB = texture(u_texB, coverUv(v_uv, u_res, u_texResB)).rgb;' + #10 +
    '  float edge = mix(-0.04, 1.04, smoothstep(0.0, 1.0, u_progress));' + #10 +
    '  float mask = 1.0 - smoothstep(edge - 0.025, edge + 0.025, v_uv.x);' + #10 +
    '  fragColor = vec4(mix(colA, colB, mask), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_LEFT_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float t = smoothstep(0.0, 1.0, u_progress);' + #10 +
    '  if (v_uv.x < 1.0 - t) {' + #10 +
    '    vec2 uvA = coverUv(vec2(v_uv.x + t, v_uv.y), u_res, u_texResA);' + #10 +
    '    fragColor = vec4(texture(u_texA, uvA).rgb, 1.0);' + #10 +
    '  } else {' + #10 +
    '    vec2 uvB = coverUv(vec2(v_uv.x - (1.0 - t), v_uv.y), u_res, u_texResB);' + #10 +
    '    fragColor = vec4(texture(u_texB, uvB).rgb, 1.0);' + #10 +
    '  }' + #10 +
    '}' + #10 +
    '';

  EMBED_RIGHT_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float t = smoothstep(0.0, 1.0, u_progress);' + #10 +
    '  if (v_uv.x < t) {' + #10 +
    '    vec2 uvB = coverUv(vec2(v_uv.x + (1.0 - t), v_uv.y), u_res, u_texResB);' + #10 +
    '    fragColor = vec4(texture(u_texB, uvB).rgb, 1.0);' + #10 +
    '  } else {' + #10 +
    '    vec2 uvA = coverUv(vec2(v_uv.x - t, v_uv.y), u_res, u_texResA);' + #10 +
    '    fragColor = vec4(texture(u_texA, uvA).rgb, 1.0);' + #10 +
    '  }' + #10 +
    '}' + #10 +
    '';

  EMBED_CENTER_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  vec3 colA = texture(u_texA, coverUv(v_uv, u_res, u_texResA)).rgb;' + #10 +
    '  vec3 colB = texture(u_texB, coverUv(v_uv, u_res, u_texResB)).rgb;' + #10 +
    '  vec2 d = abs(v_uv - 0.5) * 2.0;' + #10 +
    '  float boxDist = max(d.x, d.y);' + #10 +
    '  float r = mix(-0.03, 1.04, smoothstep(0.0, 1.0, u_progress));' + #10 +
    '  float mask = 1.0 - smoothstep(r - 0.025, r + 0.025, boxDist);' + #10 +
    '  fragColor = vec4(mix(colA, colB, mask), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_FILM_BURN_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '  vec2 p = vec2(v_uv.x * aspect, v_uv.y);' + #10 +
    '' + #10 +
    '  // Nuclei di perforazione organici + turbolenza della celluloide' + #10 +
    '  float coarse = fbm(p * 3.2 + vec2(1.7, 3.1));' + #10 +
    '  float detail = fbm(p * 11.5 - vec2(u_time * 0.12, u_time * 0.08));' + #10 +
    '  float grain = hash21(v_uv * u_res + fract(u_time) * 100.0) * 0.04;' + #10 +
    '' + #10 +
    '  // Tre focolai principali che si fondono mentre la pellicola fonde' + #10 +
    '  float hole1 = length(p - vec2(0.32 * aspect, 0.42)) * 0.68;' + #10 +
    '  float hole2 = length(p - vec2(0.74 * aspect, 0.63)) * 0.76;' + #10 +
    '  float hole3 = length(p - vec2(0.55 * aspect, 0.24)) * 0.88;' + #10 +
    '  float nuclei = min(min(hole1, hole2), hole3);' + #10 +
    '' + #10 +
    '  float burnField = mix(coarse, nuclei, 0.42) + detail * 0.28 + grain;' + #10 +
    '  float threshold = mix(0.20, 0.91, clamp(u_progress, 0.0, 1.0));' + #10 +
    '  float dist = burnField - threshold;' + #10 +
    '' + #10 +
    '  // Distorsione termica prima della perforazione' + #10 +
    '  float heatMask = (1.0 - smoothstep(0.0, 0.18, dist)) * step(0.0, dist);' + #10 +
    '  vec2 heatOffset = vec2(' + #10 +
    '    fbm(p * 18.0 + u_time * 1.4) - 0.5,' + #10 +
    '    fbm(p * 18.0 - u_time * 1.1) - 0.5' + #10 +
    '  ) * 0.028 * heatMask;' + #10 +
    '' + #10 +
    '  vec2 uvA = coverUv(v_uv + heatOffset, u_res, u_texResA);' + #10 +
    '  vec2 uvB = coverUv(v_uv, u_res, u_texResB);' + #10 +
    '' + #10 +
    '  vec3 colA = texture(u_texA, uvA).rgb;' + #10 +
    '  vec3 colB = texture(u_texB, uvB).rgb;' + #10 +
    '' + #10 +
    '  // Annerimento da fuliggine e carbonizzazione' + #10 +
    '  float charZone = 1.0 - smoothstep(0.012, 0.11, dist);' + #10 +
    '  colA = mix(colA, colA * vec3(0.16, 0.10, 0.07), charZone * 0.92);' + #10 +
    '' + #10 +
    '  // Fronte incandescente della brace' + #10 +
    '  float emberCore = 1.0 - smoothstep(0.0, 0.036, abs(dist - 0.012));' + #10 +
    '  float emberFlicker = 0.78 + 0.45 * noise2D(p * 26.0 + u_time * 4.2);' + #10 +
    '  vec3 emberColor = mix(vec3(0.95, 0.22, 0.03), vec3(1.0, 0.86, 0.38), emberCore * emberFlicker);' + #10 +
    '' + #10 +
    '  // Perforazione netta che lascia trasparire il nuovo fotogramma' + #10 +
    '  float holeMask = 1.0 - smoothstep(-0.010, 0.008, dist);' + #10 +
    '  vec3 outCol = mix(colA, colB, holeMask);' + #10 +
    '' + #10 +
    '  // Scia luminosa di brace attorno al bordo bruciato' + #10 +
    '  float activeMask = smoothstep(0.0, 0.04, u_progress) * (1.0 - smoothstep(0.94, 1.0, u_progress));' + #10 +
    '  outCol += emberColor * emberCore * 1.45 * emberFlicker * activeMask;' + #10 +
    '  outCol = mix(outCol, colB, smoothstep(0.95, 1.0, u_progress));' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_NATURAL_WAVE_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '  vec2 p = vec2(v_uv.x * aspect, v_uv.y);' + #10 +
    '' + #10 +
    '  // Avanzamento diagonale naturale dell''onda con curvatura organica' + #10 +
    '  float sweepCoord = v_uv.x * 0.78 + v_uv.y * 0.22;' + #10 +
    '  float swell = sin(v_uv.y * 6.5 - u_time * 1.6) * 0.032' + #10 +
    '              + sin(v_uv.y * 13.0 + u_time * 2.3) * 0.014;' + #10 +
    '  float turbulence = (fbm(p * 5.2 + vec2(-u_time * 0.45, u_time * 0.22)) - 0.5) * 0.14;' + #10 +
    '' + #10 +
    '  float frontPos = mix(-0.07, 1.07, clamp(u_progress, 0.0, 1.0));' + #10 +
    '  float waveEdge = frontPos + swell + turbulence;' + #10 +
    '  float delta = sweepCoord - waveEdge;' + #10 +
    '' + #10 +
    '  // Rifrazione liquida davanti e sotto la massa d''acqua' + #10 +
    '  float rippleBand = exp(-pow(delta / 0.11, 2.0));' + #10 +
    '  vec2 waterNormal = vec2(' + #10 +
    '    fbm(p * 14.0 + vec2(u_time * 0.9, 0.0)) - 0.5,' + #10 +
    '    fbm(p * 14.0 + vec2(0.0, u_time * 0.9)) - 0.5' + #10 +
    '  );' + #10 +
    '  vec2 refractUvA = coverUv(v_uv + waterNormal * 0.045 * rippleBand, u_res, u_texResA);' + #10 +
    '  vec2 refractUvB = coverUv(v_uv - waterNormal * 0.018 * rippleBand, u_res, u_texResB);' + #10 +
    '' + #10 +
    '  vec3 colA = texture(u_texA, refractUvA).rgb;' + #10 +
    '  vec3 colB = texture(u_texB, refractUvB).rgb;' + #10 +
    '' + #10 +
    '  // Transizione morbida dietro l''onda' + #10 +
    '  float washedMask = 1.0 - smoothstep(-0.045, 0.035, delta);' + #10 +
    '' + #10 +
    '  // Tinta profonda dell''acqua nella zona di cresta' + #10 +
    '  float waterDepth = (1.0 - smoothstep(0.0, 0.10, abs(delta))) * 0.45;' + #10 +
    '  vec3 waterTint = vec3(0.06, 0.28, 0.42);' + #10 +
    '  vec3 blended = mix(colA, colB, washedMask);' + #10 +
    '  blended = mix(blended, mix(blended, waterTint, 0.55), waterDepth);' + #10 +
    '' + #10 +
    '  // Schiuma organica sulla cresta dell''onda' + #10 +
    '  float foamNoise = fbm(p * 24.0 + vec2(-u_time * 1.3, u_time * 0.5));' + #10 +
    '  float crestBand = 1.0 - smoothstep(0.002, 0.048, abs(delta));' + #10 +
    '  float foamBubbles = smoothstep(0.36, 0.76, foamNoise + crestBand * 0.42) * crestBand;' + #10 +
    '  float activeMask = smoothstep(0.0, 0.05, u_progress) * (1.0 - smoothstep(0.93, 1.0, u_progress));' + #10 +
    '' + #10 +
    '  vec3 foamColor = vec3(0.90, 0.96, 1.0);' + #10 +
    '  blended = mix(blended, foamColor, clamp(foamBubbles * 0.88 * activeMask, 0.0, 1.0));' + #10 +
    '' + #10 +
    '  // Riflesso speculare umido sulla cresta' + #10 +
    '  float spec = pow(max(0.0, crestBand * foamNoise), 2.0) * 0.35 * activeMask;' + #10 +
    '  blended += vec3(0.75, 0.90, 1.0) * spec;' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(blended, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_RAIN_MELT_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '  vec2 p = vec2(v_uv.x * aspect, v_uv.y);' + #10 +
    '' + #10 +
    '  // Rivoli verticali di pioggia che scendono e sciolgono il pigmento' + #10 +
    '  float streakCoarse = fbm(vec2(p.x * 16.0, p.y * 1.4 - u_time * 0.55));' + #10 +
    '  float streakFine = fbm(vec2(p.x * 42.0, p.y * 2.8 - u_time * 1.15));' + #10 +
    '  float streaks = streakCoarse * 0.65 + streakFine * 0.35;' + #10 +
    '' + #10 +
    '  // Gocce d''impatto circolari distribuite su una griglia sfalsata' + #10 +
    '  vec2 dropGrid = p * vec2(7.5, 6.0) + vec2(0.0, -u_time * 0.18);' + #10 +
    '  vec2 cell = floor(dropGrid);' + #10 +
    '  vec2 local = fract(dropGrid) - 0.5;' + #10 +
    '  float cellRand = hash21(cell);' + #10 +
    '  vec2 dropCenter = vec2(hash21(cell + 7.3) - 0.5, hash21(cell + 19.1) - 0.5) * 0.55;' + #10 +
    '  float dropDist = length(local - dropCenter);' + #10 +
    '  float splash = (1.0 - smoothstep(0.0, 0.45, dropDist)) * (0.35 + 0.65 * cellRand);' + #10 +
    '' + #10 +
    '  // Campo di dissolvimento: rivoli verticali + colata dall''alto + impatti gocce' + #10 +
    '  float gravityBias = v_uv.y * 0.22;' + #10 +
    '  float meltField = streaks * 0.62 + gravityBias + (1.0 - splash) * 0.18;' + #10 +
    '' + #10 +
    '  float threshold = mix(0.22, 0.85, clamp(u_progress, 0.0, 1.0));' + #10 +
    '  float dist = meltField - threshold;' + #10 +
    '' + #10 +
    '  float activeMask = smoothstep(0.0, 0.04, u_progress) * (1.0 - smoothstep(0.94, 1.0, u_progress));' + #10 +
    '' + #10 +
    '  // Scioglimento del colore verso il basso (v_uv.y=0 e'' in alto, quindi +y scende verso il basso)' + #10 +
    '  float meltBand = (1.0 - smoothstep(0.0, 0.24, dist)) * step(-0.02, dist);' + #10 +
    '  float dripAmt = (0.015 + 0.075 * streakFine) * meltBand * (0.4 + 0.6 * u_progress);' + #10 +
    '  float smearWobble = (fbm(p * 18.0 + vec2(0.0, -u_time * 1.6)) - 0.5) * 0.016 * meltBand;' + #10 +
    '' + #10 +
    '  vec2 uvA = coverUv(v_uv + vec2(smearWobble, -dripAmt), u_res, u_texResA);' + #10 +
    '  vec2 uvA2 = coverUv(v_uv + vec2(-smearWobble * 0.5, -dripAmt * 1.65), u_res, u_texResA);' + #10 +
    '  vec2 uvB = coverUv(v_uv, u_res, u_texResB);' + #10 +
    '' + #10 +
    '  // Media morbida di due campioni scolati per simulare il pigmento diluito nell''acqua' + #10 +
    '  vec3 paintA = mix(texture(u_texA, uvA).rgb, texture(u_texA, uvA2).rgb, 0.45);' + #10 +
    '  vec3 colB = texture(u_texB, uvB).rgb;' + #10 +
    '' + #10 +
    '  // Bordo bagnato con leggera saturazione del colore che cola prima di lavarsi via' + #10 +
    '  float wetEdge = (1.0 - smoothstep(0.0, 0.055, abs(dist))) * activeMask;' + #10 +
    '  float lumA = dot(paintA, vec3(0.2126, 0.7152, 0.0722));' + #10 +
    '  vec3 saturatedPaint = mix(vec3(lumA), paintA, 1.38) * 0.88;' + #10 +
    '  paintA = mix(paintA, saturatedPaint, wetEdge * 0.8);' + #10 +
    '' + #10 +
    '  float revealMask = 1.0 - smoothstep(-0.022, 0.022, dist);' + #10 +
    '  vec3 outCol = mix(paintA, colB, revealMask);' + #10 +
    '' + #10 +
    '  // Riflessi sottili di gocce e scie d''acqua lungo il fronte di lavaggio' + #10 +
    '  float rainSheen = pow(max(0.0, streakFine * wetEdge), 1.6) * 0.42;' + #10 +
    '  outCol += vec3(0.78, 0.86, 0.95) * rainSheen;' + #10 +
    '  outCol = mix(outCol, colB, smoothstep(0.95, 1.0, u_progress));' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_INK_DISSOLVE_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '  vec2 p = vec2(v_uv.x * aspect, v_uv.y);' + #10 +
    '' + #10 +
    '  float fiber = fbm(p * 6.0);' + #10 +
    '  float fineGrain = fbm(p * 28.0);' + #10 +
    '  float bleedMap = fiber * 0.72 + fineGrain * 0.28;' + #10 +
    '' + #10 +
    '  float threshold = mix(0.12, 0.83, clamp(u_progress, 0.0, 1.0));' + #10 +
    '  float delta = bleedMap - threshold;' + #10 +
    '' + #10 +
    '  vec2 uvA = coverUv(v_uv, u_res, u_texResA);' + #10 +
    '  vec2 uvB = coverUv(v_uv, u_res, u_texResB);' + #10 +
    '' + #10 +
    '  vec3 colA = texture(u_texA, uvA).rgb;' + #10 +
    '  vec3 colB = texture(u_texB, uvB).rgb;' + #10 +
    '' + #10 +
    '  float inkRing = (1.0 - smoothstep(0.0, 0.05, abs(delta))) * 0.65;' + #10 +
    '  float activeMask = smoothstep(0.0, 0.04, u_progress) * (1.0 - smoothstep(0.95, 1.0, u_progress));' + #10 +
    '' + #10 +
    '  float reveal = 1.0 - smoothstep(-0.025, 0.025, delta);' + #10 +
    '  vec3 outCol = mix(colA, colB, reveal);' + #10 +
    '  outCol = mix(outCol, vec3(0.04, 0.05, 0.07), inkRing * activeMask);' + #10 +
    '  outCol = mix(outCol, colB, smoothstep(0.95, 1.0, u_progress));' + #10 +
    '' + #10 +
    '  fragColor = vec4(outCol, 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_PRISM_WIPE_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float diag = v_uv.x * 0.72 + v_uv.y * 0.28;' + #10 +
    '  float front = mix(-0.05, 1.05, clamp(u_progress, 0.0, 1.0));' + #10 +
    '  float dist = diag - front;' + #10 +
    '' + #10 +
    '  float glassBand = exp(-pow(dist / 0.065, 2.0));' + #10 +
    '  float activeMask = smoothstep(0.0, 0.05, u_progress) * (1.0 - smoothstep(0.94, 1.0, u_progress));' + #10 +
    '  float shift = 0.024 * glassBand * activeMask;' + #10 +
    '' + #10 +
    '  vec2 uvA = coverUv(v_uv, u_res, u_texResA);' + #10 +
    '  vec2 uvB = coverUv(v_uv, u_res, u_texResB);' + #10 +
    '' + #10 +
    '  vec3 colA = vec3(' + #10 +
    '    texture(u_texA, uvA + vec2(shift, 0.0)).r,' + #10 +
    '    texture(u_texA, uvA).g,' + #10 +
    '    texture(u_texA, uvA - vec2(shift, 0.0)).b' + #10 +
    '  );' + #10 +
    '  vec3 colB = vec3(' + #10 +
    '    texture(u_texB, uvB + vec2(shift * 0.6, 0.0)).r,' + #10 +
    '    texture(u_texB, uvB).g,' + #10 +
    '    texture(u_texB, uvB - vec2(shift * 0.6, 0.0)).b' + #10 +
    '  );' + #10 +
    '' + #10 +
    '  float reveal = 1.0 - smoothstep(-0.02, 0.02, dist);' + #10 +
    '  vec3 outCol = mix(colA, colB, reveal);' + #10 +
    '  outCol += vec3(0.16, 0.22, 0.30) * glassBand * 0.35 * activeMask;' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_EARTHQUAKE_COLLAPSE_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'vec2 eqSlabCenter(vec2 cid) {' + #10 +
    '  return cid + vec2(' + #10 +
    '    0.18 + 0.64 * hash21(cid + vec2(11.3, 27.9)),' + #10 +
    '    0.18 + 0.64 * hash21(cid + vec2(53.1, 7.4))' + #10 +
    '  );' + #10 +
    '}' + #10 +
    '' + #10 +
    'void eqVoronoi(vec2 pt, out vec2 bestCell, out float edgeDist) {' + #10 +
    '  vec2 wp = pt + vec2(' + #10 +
    '    fbm(pt * 2.3 + vec2(3.1, 1.4)) - 0.5,' + #10 +
    '    fbm(pt * 2.3 + vec2(9.7, 5.2)) - 0.5' + #10 +
    '  ) * 0.28;' + #10 +
    '  vec2 n = floor(wp);' + #10 +
    '  vec2 f = fract(wp);' + #10 +
    '  float d1 = 8.0;' + #10 +
    '  float d2 = 8.0;' + #10 +
    '  bestCell = n;' + #10 +
    '  for (int dy = -1; dy <= 1; dy++) {' + #10 +
    '    for (int dx = -1; dx <= 1; dx++) {' + #10 +
    '      vec2 g = vec2(float(dx), float(dy));' + #10 +
    '      vec2 cid = n + g;' + #10 +
    '      vec2 c = eqSlabCenter(cid) - n;' + #10 +
    '      vec2 r = c - f;' + #10 +
    '      float d = dot(r, r);' + #10 +
    '      if (d < d1) {' + #10 +
    '        d2 = d1;' + #10 +
    '        d1 = d;' + #10 +
    '        bestCell = cid;' + #10 +
    '      } else if (d < d2) {' + #10 +
    '        d2 = d;' + #10 +
    '      }' + #10 +
    '    }' + #10 +
    '  }' + #10 +
    '  edgeDist = (sqrt(d2) - sqrt(d1)) * 0.72;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '  vec2 grid = vec2(max(5.0, floor(5.0 * aspect + 0.5)), 5.0);' + #10 +
    '  float p = clamp(u_progress, 0.0, 1.0);' + #10 +
    '' + #10 +
    '  float activeMask = smoothstep(0.0, 0.04, p) * (1.0 - smoothstep(0.94, 1.0, p));' + #10 +
    '  float shakeEnv = sin(clamp(p / 0.65, 0.0, 1.0) * 3.14159265) * activeMask;' + #10 +
    '  vec2 shakeOffset = vec2(' + #10 +
    '    sin(u_time * 47.0) * 0.011 + cos(u_time * 79.0) * 0.005,' + #10 +
    '    cos(u_time * 57.0) * 0.009 + sin(u_time * 83.0) * 0.004' + #10 +
    '  ) * shakeEnv;' + #10 +
    '' + #10 +
    '  vec2 q = v_uv * grid;' + #10 +
    '  vec2 baseCell = floor(q);' + #10 +
    '' + #10 +
    '  bool hitSlab = false;' + #10 +
    '  float bestDepth = -99.0;' + #10 +
    '  vec2 bestOrigUv = v_uv;' + #10 +
    '  float bestEdge = 1.0;' + #10 +
    '  float bestFallT = 0.0;' + #10 +
    '  float bestCrackBuild = 0.0;' + #10 +
    '  float crackShadow = 0.0;' + #10 +
    '' + #10 +
    '  for (int dy = -6; dy <= 1; dy++) {' + #10 +
    '    for (int dx = -1; dx <= 1; dx++) {' + #10 +
    '      vec2 cid = baseCell + vec2(float(dx), float(dy));' + #10 +
    '      if (cid.x < -1.0 || cid.x > grid.x || cid.y < -1.0 || cid.y > grid.y) continue;' + #10 +
    '' + #10 +
    '      float rnd = hash21(cid + vec2(4.2, 19.8));' + #10 +
    '      float rowNorm = clamp(cid.y / grid.y, 0.0, 1.0);' + #10 +
    '      float trigger = mix(0.08, 0.56, (1.0 - rowNorm) * 0.58 + rnd * 0.42);' + #10 +
    '      float fallT = clamp((p - trigger) / 0.40, 0.0, 1.0);' + #10 +
    '      if (fallT >= 1.0) continue;' + #10 +
    '' + #10 +
    '      float dropY = pow(fallT, 1.85) * (grid.y + 1.35);' + #10 +
    '      float driftX = (hash21(cid + vec2(31.7, 8.3)) - 0.5) * 0.55 * fallT;' + #10 +
    '      float tilt = (hash21(cid + vec2(71.1, 13.5)) - 0.5) * 0.46 * fallT;' + #10 +
    '' + #10 +
    '      vec2 center = eqSlabCenter(cid);' + #10 +
    '      vec2 rel = q - (center + vec2(driftX, dropY));' + #10 +
    '      float cs = cos(-tilt);' + #10 +
    '      float sn = sin(-tilt);' + #10 +
    '      vec2 origQ = center + vec2(rel.x * cs - rel.y * sn, rel.x * sn + rel.y * cs);' + #10 +
    '      vec2 origUv = origQ / grid;' + #10 +
    '' + #10 +
    '      if (origUv.x < 0.0 || origUv.x > 1.0 || origUv.y < 0.0 || origUv.y > 1.0) continue;' + #10 +
    '      if (dot(origQ - center, origQ - center) > 1.45) continue;' + #10 +
    '' + #10 +
    '      vec2 owner;' + #10 +
    '      float edgeDist;' + #10 +
    '      eqVoronoi(origQ, owner, edgeDist);' + #10 +
    '      if (length(owner - cid) < 0.1) {' + #10 +
    '        float crackBuild = smoothstep(0.0, max(0.08, trigger), p) * smoothstep(0.0, 0.03, p);' + #10 +
    '        float crackGap = mix(0.0, 0.036, crackBuild) + fallT * 0.025;' + #10 +
    '        if (edgeDist > crackGap) {' + #10 +
    '          float depth = (1.0 - fallT) * 2.0 + rnd * 0.5;' + #10 +
    '          if (!hitSlab || depth > bestDepth) {' + #10 +
    '            hitSlab = true;' + #10 +
    '            bestDepth = depth;' + #10 +
    '            bestOrigUv = origUv + shakeOffset * (1.0 - fallT * 0.6);' + #10 +
    '            bestEdge = edgeDist - crackGap;' + #10 +
    '            bestFallT = fallT;' + #10 +
    '            bestCrackBuild = crackBuild;' + #10 +
    '          }' + #10 +
    '        } else {' + #10 +
    '          crackShadow = max(crackShadow, crackBuild);' + #10 +
    '        }' + #10 +
    '      }' + #10 +
    '    }' + #10 +
    '  }' + #10 +
    '' + #10 +
    '  vec2 uvB = coverUv(v_uv + shakeOffset * 0.12, u_res, u_texResB);' + #10 +
    '  vec3 colB = texture(u_texB, uvB).rgb;' + #10 +
    '' + #10 +
    '  // Polvere sismica e ombra nelle fessure che scoprono il nuovo sfondo' + #10 +
    '  float dustField = fbm(vec2(v_uv.x * aspect, v_uv.y) * 7.5 + vec2(0.0, -u_time * 0.35));' + #10 +
    '  float dustBand = clamp(crackShadow * 0.75 + dustField * 0.45, 0.0, 1.0) * activeMask;' + #10 +
    '  vec3 dustCol = mix(colB, vec3(0.42, 0.38, 0.34), dustBand * 0.30);' + #10 +
    '  dustCol *= (1.0 - crackShadow * 0.38 * activeMask);' + #10 +
    '' + #10 +
    '  vec3 outCol = dustCol;' + #10 +
    '  if (hitSlab) {' + #10 +
    '    vec2 uvA = coverUv(clamp(bestOrigUv, 0.0, 1.0), u_res, u_texResA);' + #10 +
    '    vec3 colA = texture(u_texA, uvA).rgb;' + #10 +
    '    float edgeBevel = (1.0 - smoothstep(0.0, 0.045, bestEdge)) * bestCrackBuild;' + #10 +
    '    colA = mix(colA, colA * 0.45 + vec3(0.08, 0.07, 0.06), edgeBevel * 0.85);' + #10 +
    '    colA *= mix(1.0, 0.72, bestFallT * 0.65);' + #10 +
    '    outCol = colA;' + #10 +
    '  }' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_PUZZLE_BUILD_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float jigsawEdgeContrib(float t, float n, float dir) {' + #10 +
    '  vec2 kp = vec2(t, n * dir);' + #10 +
    '  float neck = max(abs(kp.x) - 0.058, max(-kp.y - 0.02, kp.y - 0.16));' + #10 +
    '  float head = length(kp - vec2(0.0, 0.165)) - 0.128;' + #10 +
    '  return min(neck, head);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float jigsawPieceDist(vec2 q, vec2 cid, vec2 grid) {' + #10 +
    '  vec2 lp = q - cid;' + #10 +
    '  vec2 b = abs(lp - 0.5) - 0.5;' + #10 +
    '  float d = length(max(b, 0.0)) + min(max(b.x, b.y), 0.0);' + #10 +
    '' + #10 +
    '  if (cid.x < grid.x - 0.5) {' + #10 +
    '    float dir = hash21(vec2(cid.x + 1.0, cid.y) + vec2(17.3, 41.9)) > 0.5 ? 1.0 : -1.0;' + #10 +
    '    float knob = jigsawEdgeContrib(lp.y - 0.5, lp.x - 1.0, dir);' + #10 +
    '    d = dir > 0.0 ? min(d, knob) : max(d, -knob);' + #10 +
    '  }' + #10 +
    '  if (cid.x > 0.5) {' + #10 +
    '    float dir = hash21(vec2(cid.x, cid.y) + vec2(17.3, 41.9)) > 0.5 ? -1.0 : 1.0;' + #10 +
    '    float knob = jigsawEdgeContrib(lp.y - 0.5, -lp.x, dir);' + #10 +
    '    d = dir > 0.0 ? min(d, knob) : max(d, -knob);' + #10 +
    '  }' + #10 +
    '  if (cid.y < grid.y - 0.5) {' + #10 +
    '    float dir = hash21(vec2(cid.x, cid.y + 1.0) + vec2(83.7, 19.4)) > 0.5 ? 1.0 : -1.0;' + #10 +
    '    float knob = jigsawEdgeContrib(lp.x - 0.5, lp.y - 1.0, dir);' + #10 +
    '    d = dir > 0.0 ? min(d, knob) : max(d, -knob);' + #10 +
    '  }' + #10 +
    '  if (cid.y > 0.5) {' + #10 +
    '    float dir = hash21(vec2(cid.x, cid.y) + vec2(83.7, 19.4)) > 0.5 ? -1.0 : 1.0;' + #10 +
    '    float knob = jigsawEdgeContrib(lp.x - 0.5, -lp.y, dir);' + #10 +
    '    d = dir > 0.0 ? min(d, knob) : max(d, -knob);' + #10 +
    '  }' + #10 +
    '  return d;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '  vec2 grid = vec2(max(5.0, floor(5.0 * aspect + 0.5)), 5.0);' + #10 +
    '  float p = clamp(u_progress, 0.0, 1.0);' + #10 +
    '' + #10 +
    '  vec2 q = v_uv * grid;' + #10 +
    '  vec2 baseCell = floor(q);' + #10 +
    '' + #10 +
    '  vec2 uvA = coverUv(v_uv, u_res, u_texResA);' + #10 +
    '  vec2 uvB = coverUv(v_uv, u_res, u_texResB);' + #10 +
    '  vec3 colA = texture(u_texA, uvA).rgb;' + #10 +
    '  vec3 colB = texture(u_texB, uvB).rgb;' + #10 +
    '' + #10 +
    '  // Traccia del reticolo puzzle mantenuta attiva finche'' la nuova immagine non e'' completata,' + #10 +
    '  // poi svanisce completamente lasciando lo sfondo finale pulito' + #10 +
    '  float traceLife = smoothstep(0.0, 0.04, p) * (1.0 - smoothstep(0.78, 0.95, p));' + #10 +
    '' + #10 +
    '  float staticMinAbs = 10.0;' + #10 +
    '  float lockedCoverage = 0.0;' + #10 +
    '  bool hasPlaced = false;' + #10 +
    '  float bestPlacedOrder = -1.0;' + #10 +
    '  vec2 bestSampleUv = uvB;' + #10 +
    '  float bestPieceDist = 1.0;' + #10 +
    '  float bestLocalT = 1.0;' + #10 +
    '  float dropShadow = 0.0;' + #10 +
    '' + #10 +
    '  for (int dy = -1; dy <= 1; dy++) {' + #10 +
    '    for (int dx = -1; dx <= 1; dx++) {' + #10 +
    '      vec2 cid = baseCell + vec2(float(dx), float(dy));' + #10 +
    '      if (cid.x < 0.0 || cid.x >= grid.x || cid.y < 0.0 || cid.y >= grid.y) continue;' + #10 +
    '' + #10 +
    '      float staticD = jigsawPieceDist(q, cid, grid);' + #10 +
    '      staticMinAbs = min(staticMinAbs, abs(staticD));' + #10 +
    '' + #10 +
    '      float wave = (cid.x / grid.x) * 0.30 + (cid.y / grid.y) * 0.19;' + #10 +
    '      float delay = 0.02 + wave + hash21(cid + vec2(5.1, 23.7)) * 0.24;' + #10 +
    '      float localT = clamp((p - delay) / 0.15, 0.0, 1.0);' + #10 +
    '' + #10 +
    '      if (localT > 0.0) {' + #10 +
    '        // Evita che le giunzioni tra due tessere gia'' posate lascino trapelare lo sfondo vecchio' + #10 +
    '        lockedCoverage += (1.0 - smoothstep(-0.004, 0.006, staticD)) * smoothstep(0.92, 1.0, localT);' + #10 +
    '' + #10 +
    '        // Effetto atterraggio morbido della tessera che si incastra sopra il vecchio sfondo' + #10 +
    '        float ease = 1.0 - pow(1.0 - localT, 3.0);' + #10 +
    '        float flyScale = mix(1.16, 1.0, ease);' + #10 +
    '        vec2 liftOffset = vec2(' + #10 +
    '          (hash21(cid + vec2(9.2, 3.4)) - 0.5) * 0.12,' + #10 +
    '          -0.16' + #10 +
    '        ) * (1.0 - ease);' + #10 +
    '' + #10 +
    '        vec2 center = cid + 0.5;' + #10 +
    '        vec2 pieceQ = (q - center - liftOffset) / flyScale + center;' + #10 +
    '        float pieceD = jigsawPieceDist(pieceQ, cid, grid);' + #10 +
    '' + #10 +
    '        // Ombra proiettata sotto la tessera in fase di posa' + #10 +
    '        vec2 shadowQ = (q - center - liftOffset - vec2(0.05, 0.06) * (1.0 - ease)) / flyScale + center;' + #10 +
    '        float shadowD = jigsawPieceDist(shadowQ, cid, grid);' + #10 +
    '        float softSh = (1.0 - smoothstep(-0.02, 0.09, shadowD)) * (1.0 - ease * 0.72);' + #10 +
    '        dropShadow = max(dropShadow, softSh * 0.52);' + #10 +
    '' + #10 +
    '        if (pieceD <= 0.002) {' + #10 +
    '          // Le tessere in volo stanno sopra a quelle gia'' posate' + #10 +
    '          float zOrder = (localT < 1.0) ? (2.0 + localT) : 1.0;' + #10 +
    '          if (!hasPlaced || zOrder > bestPlacedOrder || (zOrder == bestPlacedOrder && pieceD < bestPieceDist)) {' + #10 +
    '            hasPlaced = true;' + #10 +
    '            bestPlacedOrder = zOrder;' + #10 +
    '            bestPieceDist = pieceD;' + #10 +
    '            bestLocalT = localT;' + #10 +
    '            bestSampleUv = coverUv(pieceQ / grid, u_res, u_texResB);' + #10 +
    '          }' + #10 +
    '        }' + #10 +
    '      }' + #10 +
    '    }' + #10 +
    '  }' + #10 +
    '' + #10 +
    '  // Vecchio sfondo con lieve traccia guida dei solchi puzzle (e copertura completa sotto le tessere bloccate)' + #10 +
    '  vec3 baseCol = colA * (1.0 - dropShadow);' + #10 +
    '  float guideGroove = (1.0 - smoothstep(0.004, 0.026, staticMinAbs)) * traceLife * 0.24;' + #10 +
    '  baseCol = mix(baseCol, baseCol * 0.45 + vec3(0.18, 0.16, 0.13), guideGroove);' + #10 +
    '  baseCol = mix(baseCol, colB, clamp(lockedCoverage, 0.0, 1.0));' + #10 +
    '' + #10 +
    '  vec3 outCol = baseCol;' + #10 +
    '  if (hasPlaced) {' + #10 +
    '    vec3 tileCol = texture(u_texB, bestSampleUv).rgb;' + #10 +
    '    float edgeAbs = abs(bestPieceDist);' + #10 +
    '' + #10 +
    '    // Solco netto ed evidenziatura smussata lungo il contorno ad incastro finche'' non e'' completato' + #10 +
    '    float slotGroove = (1.0 - smoothstep(0.004, 0.028, edgeAbs)) * traceLife;' + #10 +
    '    float bevelGlow = (1.0 - smoothstep(0.015, 0.055, edgeAbs)) * (1.0 - slotGroove) * traceLife;' + #10 +
    '    tileCol = mix(tileCol, vec3(0.06, 0.07, 0.09), slotGroove * 0.82);' + #10 +
    '    tileCol += vec3(0.18, 0.15, 0.10) * bevelGlow * 0.45;' + #10 +
    '' + #10 +
    '    float antiAlias = (bestLocalT < 0.999) ? (1.0 - smoothstep(-0.008, 0.002, bestPieceDist)) : 1.0;' + #10 +
    '    float settleFlash = sin(bestLocalT * 3.14159265) * 0.08 * (1.0 - step(0.99, bestLocalT));' + #10 +
    '    outCol = mix(baseCol, tileCol + vec3(0.12, 0.10, 0.06) * settleFlash, antiAlias);' + #10 +
    '  }' + #10 +
    '' + #10 +
    '  // Assicura la scomparsa totale di qualsiasi traccia delle giunzioni a completamento' + #10 +
    '  outCol = mix(outCol, colB, smoothstep(0.88, 0.96, p));' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_KALEIDO_PRISM_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '  float p = clamp(u_progress, 0.0, 1.0);' + #10 +
    '  float activeMask = smoothstep(0.0, 0.06, p) * (1.0 - smoothstep(0.92, 1.0, p));' + #10 +
    '' + #10 +
    '  vec2 centered = (v_uv - 0.5) * vec2(aspect, 1.0);' + #10 +
    '  float r = length(centered);' + #10 +
    '  float ang = atan(centered.y, centered.x);' + #10 +
    '' + #10 +
    '  // Specchio caleidoscopico a 8 settori con torsione morbida' + #10 +
    '  float twist = sin(p * 3.14159265) * 0.72;' + #10 +
    '  float sectors = 8.0;' + #10 +
    '  float sectorAngle = 6.2831853 / sectors;' + #10 +
    '  float folded = mod(ang + twist, sectorAngle);' + #10 +
    '  folded = abs(folded - sectorAngle * 0.5);' + #10 +
    '' + #10 +
    '  float facetRing = floor(r * 6.5) * 0.12;' + #10 +
    '  vec2 kaleidoP = vec2(cos(folded + facetRing), sin(folded + facetRing)) * r;' + #10 +
    '  vec2 kaleidoUv = vec2(kaleidoP.x / aspect, kaleidoP.y) + 0.5;' + #10 +
    '' + #10 +
    '  float kStrength = pow(sin(p * 3.14159265), 1.35) * 0.85;' + #10 +
    '  vec2 sampleUvA = mix(v_uv, kaleidoUv, kStrength * 0.75);' + #10 +
    '  vec2 sampleUvB = mix(v_uv, kaleidoUv, kStrength * 0.62);' + #10 +
    '' + #10 +
    '  float chroma = 0.014 * activeMask * sin(p * 3.14159265);' + #10 +
    '  vec2 dir = normalize(centered + vec2(0.0001));' + #10 +
    '' + #10 +
    '  vec3 colA = vec3(' + #10 +
    '    texture(u_texA, coverUv(sampleUvA + dir * chroma, u_res, u_texResA)).r,' + #10 +
    '    texture(u_texA, coverUv(sampleUvA, u_res, u_texResA)).g,' + #10 +
    '    texture(u_texA, coverUv(sampleUvA - dir * chroma, u_res, u_texResA)).b' + #10 +
    '  );' + #10 +
    '  vec3 colB = vec3(' + #10 +
    '    texture(u_texB, coverUv(sampleUvB + dir * chroma, u_res, u_texResB)).r,' + #10 +
    '    texture(u_texB, coverUv(sampleUvB, u_res, u_texResB)).g,' + #10 +
    '    texture(u_texB, coverUv(sampleUvB - dir * chroma, u_res, u_texResB)).b' + #10 +
    '  );' + #10 +
    '' + #10 +
    '  // Onda radiale sfaccettata dal centro verso i bordi' + #10 +
    '  float crystalWave = r * 0.72 + abs(sin(ang * 4.0)) * 0.14 + fbm(centered * 5.0) * 0.14;' + #10 +
    '  float front = mix(-0.08, 1.12, p);' + #10 +
    '  float reveal = 1.0 - smoothstep(front - 0.09, front + 0.09, crystalWave);' + #10 +
    '' + #10 +
    '  float seam = (1.0 - smoothstep(0.0, 0.025, abs(folded - sectorAngle * 0.25))) * 0.35' + #10 +
    '             + (1.0 - smoothstep(0.0, 0.09, abs(crystalWave - front))) * 0.85;' + #10 +
    '' + #10 +
    '  vec3 outCol = mix(colA, colB, reveal);' + #10 +
    '  vec3 goldGlint = mix(vec3(0.96, 0.62, 0.14), vec3(0.24, 0.82, 0.86), 0.35);' + #10 +
    '  outCol += goldGlint * seam * 0.48 * activeMask;' + #10 +
    '  vec3 colB0 = texture(u_texB, coverUv(v_uv, u_res, u_texResB)).rgb;' + #10 +
    '  outCol = mix(outCol, colB0, smoothstep(0.95, 1.0, p));' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_BIOLUMINESCENT_SPORES_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '  vec2 p = vec2(v_uv.x * aspect, v_uv.y);' + #10 +
    '  float prog = clamp(u_progress, 0.0, 1.0);' + #10 +
    '  float activeMask = smoothstep(0.0, 0.05, prog) * (1.0 - smoothstep(0.93, 1.0, prog));' + #10 +
    '' + #10 +
    '  // Campo organico cellulare + turbolenza fluida' + #10 +
    '  vec2 swirl = vec2(' + #10 +
    '    fbm(p * 3.4 + vec2(u_time * 0.18, -u_time * 0.12)) - 0.5,' + #10 +
    '    fbm(p * 3.4 + vec2(-u_time * 0.14, u_time * 0.21)) - 0.5' + #10 +
    '  );' + #10 +
    '  vec2 cellPos = p * 3.6 + swirl * 0.75;' + #10 +
    '  vec2 n = floor(cellPos);' + #10 +
    '  vec2 f = fract(cellPos);' + #10 +
    '' + #10 +
    '  float minDist = 8.0;' + #10 +
    '  float cellRand = 0.0;' + #10 +
    '  for (int dy = -1; dy <= 1; dy++) {' + #10 +
    '    for (int dx = -1; dx <= 1; dx++) {' + #10 +
    '      vec2 g = vec2(float(dx), float(dy));' + #10 +
    '      vec2 id = n + g;' + #10 +
    '      vec2 pt = vec2(' + #10 +
    '        0.2 + 0.6 * hash21(id + vec2(3.1, 17.2)),' + #10 +
    '        0.2 + 0.6 * hash21(id + vec2(41.7, 9.5))' + #10 +
    '      );' + #10 +
    '      float d = length(g + pt - f);' + #10 +
    '      if (d < minDist) {' + #10 +
    '        minDist = d;' + #10 +
    '        cellRand = hash21(id);' + #10 +
    '      }' + #10 +
    '    }' + #10 +
    '  }' + #10 +
    '' + #10 +
    '  float portalField = minDist * 0.72 + cellRand * 0.28 + (fbm(p * 8.0) - 0.5) * 0.14;' + #10 +
    '  float threshold = mix(0.08, 1.06, prog);' + #10 +
    '  float delta = portalField - threshold;' + #10 +
    '' + #10 +
    '  vec2 uvA = coverUv(v_uv + swirl * 0.025 * (1.0 - smoothstep(0.0, 0.15, delta)) * activeMask, u_res, u_texResA);' + #10 +
    '  vec2 uvB = coverUv(v_uv, u_res, u_texResB);' + #10 +
    '' + #10 +
    '  vec3 colA = texture(u_texA, uvA).rgb;' + #10 +
    '  vec3 colB = texture(u_texB, uvB).rgb;' + #10 +
    '' + #10 +
    '  float reveal = 1.0 - smoothstep(-0.035, 0.035, delta);' + #10 +
    '  vec3 outCol = mix(colA, colB, reveal);' + #10 +
    '' + #10 +
    '  // Alone bioluminescente e micro-spore attorno al bordo dei portali' + #10 +
    '  float halo = (1.0 - smoothstep(0.0, 0.095, abs(delta))) * activeMask;' + #10 +
    '  float sparkles = smoothstep(0.74, 0.96, noise2D(p * 28.0 + vec2(u_time * 0.6, -u_time * 0.9))) * halo;' + #10 +
    '  vec3 bioCol = mix(vec3(0.12, 0.88, 0.76), vec3(0.98, 0.72, 0.18), cellRand);' + #10 +
    '  outCol += bioCol * (halo * 0.55 + sparkles * 1.15);' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_SHATTERED_GLASS_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void sgCobwebCell(vec2 pt, out vec2 cellId, out float edgeDist) {' + #10 +
    '  float r = length(pt);' + #10 +
    '  float ang = atan(pt.y, pt.x);' + #10 +
    '  float pi2 = 6.2831853;' + #10 +
    '  float a01 = mod(ang + 3.14159265, pi2) / pi2;' + #10 +
    '' + #10 +
    '  float nRadial = (fbm(pt * 4.5 + vec2(2.3, 7.1)) - 0.5) * 0.042;' + #10 +
    '  float nSpoke = (fbm(pt * 5.2 + vec2(11.4, 3.8)) - 0.5) * 0.036;' + #10 +
    '' + #10 +
    '  float rWarp = max(r + nRadial, 0.0001);' + #10 +
    '  float ringCoord = pow(rWarp, 0.66) * 4.8;' + #10 +
    '  float ir = floor(ringCoord);' + #10 +
    '  float rf = fract(ringCoord);' + #10 +
    '' + #10 +
    '  float sectors = 14.0;' + #10 +
    '  float spokeRaw = a01 * sectors + (nSpoke / max(rWarp, 0.08)) * 0.45 + hash21(vec2(ir, 3.7)) * 0.18;' + #10 +
    '  float is = mod(floor(spokeRaw), sectors);' + #10 +
    '  float sf = fract(spokeRaw);' + #10 +
    '' + #10 +
    '  float ringScale = max(0.06, 0.30 * pow(rWarp, 0.34));' + #10 +
    '  float dRing = min(rf, 1.0 - rf) * ringScale;' + #10 +
    '  float dSpoke = min(sf, 1.0 - sf) * max(rWarp, 0.035) * (pi2 / sectors);' + #10 +
    '' + #10 +
    '  edgeDist = min(dRing, dSpoke);' + #10 +
    '  cellId = vec2(ir, is);' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '  float p = clamp(u_progress, 0.0, 1.0);' + #10 +
    '  float activeMask = smoothstep(0.0, 0.03, p) * (1.0 - smoothstep(0.94, 1.0, p));' + #10 +
    '' + #10 +
    '  vec2 q = (v_uv - 0.5) * vec2(aspect, 1.0);' + #10 +
    '  float radialSpread = smoothstep(0.0, 0.22, p) * 1.45;' + #10 +
    '  float impactShake = sin(clamp(p / 0.28, 0.0, 1.0) * 3.14159265) * activeMask;' + #10 +
    '  vec2 shakeOff = vec2(sin(u_time * 61.0), cos(u_time * 73.0)) * 0.006 * impactShake;' + #10 +
    '' + #10 +
    '  bool hitShard = false;' + #10 +
    '  float bestDepth = -99.0;' + #10 +
    '  vec2 bestOrigUv = v_uv;' + #10 +
    '  float bestEdge = 1.0;' + #10 +
    '  float bestFallT = 0.0;' + #10 +
    '  float bestCrackFront = 0.0;' + #10 +
    '  float crackShadow = 0.0;' + #10 +
    '' + #10 +
    '  for (int ir = 0; ir < 6; ir++) {' + #10 +
    '    float rIn = pow(float(ir) / 4.8, 1.515);' + #10 +
    '    float rOut = pow(float(ir + 1) / 4.8, 1.515);' + #10 +
    '    float rMid = 0.5 * (rIn + rOut);' + #10 +
    '    float maxBox = 0.24 + (rOut - rIn) * 0.75 + rOut * 0.28;' + #10 +
    '    float spokeShift = hash21(vec2(float(ir), 3.7)) * 0.18;' + #10 +
    '' + #10 +
    '    for (int is = 0; is < 14; is++) {' + #10 +
    '      vec2 cid = vec2(float(ir), float(is));' + #10 +
    '      float aMid = ((float(is) + 0.5 - spokeShift) / 14.0) * 6.2831853 - 3.14159265;' + #10 +
    '      vec2 center = vec2(cos(aMid), sin(aMid)) * rMid;' + #10 +
    '' + #10 +
    '      float rnd = hash21(cid + vec2(12.7, 39.1));' + #10 +
    '      float ringNorm = clamp(float(ir) / 5.0, 0.0, 1.0);' + #10 +
    '      float trigger = mix(0.10, 0.55, ringNorm * 0.62 + rnd * 0.38);' + #10 +
    '      float fallT = clamp((p - trigger) / 0.41, 0.0, 1.0);' + #10 +
    '      if (fallT >= 1.0) continue;' + #10 +
    '' + #10 +
    '      float dropY = pow(fallT, 1.85) * 1.45;' + #10 +
    '      float driftX = cos(aMid) * 0.16 * fallT + (rnd - 0.5) * 0.14 * fallT;' + #10 +
    '      float tilt = (rnd - 0.5) * 0.68 * fallT;' + #10 +
    '' + #10 +
    '      vec2 curCenter = center + vec2(driftX, dropY);' + #10 +
    '      if (abs(q.x - curCenter.x) > maxBox || abs(q.y - curCenter.y) > maxBox) continue;' + #10 +
    '' + #10 +
    '      vec2 rel = q - curCenter;' + #10 +
    '      float cs = cos(-tilt);' + #10 +
    '      float sn = sin(-tilt);' + #10 +
    '      vec2 origQ = center + vec2(rel.x * cs - rel.y * sn, rel.x * sn + rel.y * cs);' + #10 +
    '      vec2 origUv = vec2(origQ.x / aspect, origQ.y) + 0.5;' + #10 +
    '      if (origUv.x < 0.0 || origUv.x > 1.0 || origUv.y < 0.0 || origUv.y > 1.0) continue;' + #10 +
    '' + #10 +
    '      vec2 owner;' + #10 +
    '      float edgeDist;' + #10 +
    '      sgCobwebCell(origQ, owner, edgeDist);' + #10 +
    '      if (abs(owner.x - float(ir)) < 0.1 && abs(owner.y - float(is)) < 0.1) {' + #10 +
    '        float crackFront = (1.0 - smoothstep(radialSpread - 0.12, radialSpread, rMid)) * smoothstep(0.0, 0.025, p);' + #10 +
    '        float crackGap = mix(0.0, 0.0085, crackFront) + fallT * 0.006;' + #10 +
    '        if (edgeDist > crackGap) {' + #10 +
    '          float depth = (1.0 - fallT) * 2.0 + rnd * 0.4;' + #10 +
    '          if (!hitShard || depth > bestDepth) {' + #10 +
    '            hitShard = true;' + #10 +
    '            bestDepth = depth;' + #10 +
    '            bestOrigUv = origUv + shakeOff * (1.0 - fallT * 0.7);' + #10 +
    '            bestEdge = edgeDist - crackGap;' + #10 +
    '            bestFallT = fallT;' + #10 +
    '            bestCrackFront = crackFront;' + #10 +
    '          }' + #10 +
    '        } else {' + #10 +
    '          crackShadow = max(crackShadow, crackFront);' + #10 +
    '        }' + #10 +
    '      }' + #10 +
    '    }' + #10 +
    '  }' + #10 +
    '' + #10 +
    '  vec2 uvB = coverUv(v_uv, u_res, u_texResB);' + #10 +
    '  vec3 colB = texture(u_texB, uvB).rgb;' + #10 +
    '  vec3 outCol = colB;' + #10 +
    '' + #10 +
    '  // Brillio bianco-azzurro lungo le linee di frattura aperte sul nuovo sfondo' + #10 +
    '  outCol += vec3(0.82, 0.93, 1.0) * crackShadow * 0.55 * activeMask;' + #10 +
    '' + #10 +
    '  if (hitShard) {' + #10 +
    '    vec2 uvA = coverUv(clamp(bestOrigUv, 0.0, 1.0), u_res, u_texResA);' + #10 +
    '    vec3 colA = texture(u_texA, uvA).rgb;' + #10 +
    '' + #10 +
    '    // Bordo vetroso speculare sui frammenti crepati e in caduta' + #10 +
    '    float glassBevel = (1.0 - smoothstep(0.0, 0.016, bestEdge)) * bestCrackFront;' + #10 +
    '    colA = mix(colA, vec3(0.86, 0.95, 1.0), glassBevel * 0.72 * activeMask);' + #10 +
    '    colA *= mix(1.0, 0.80, bestFallT * 0.55);' + #10 +
    '    outCol = colA;' + #10 +
    '  }' + #10 +
    '' + #10 +
    '  // Lampo dell''impatto della martellata al centro' + #10 +
    '  float centerImpact = exp(-length(q) * 11.0) * sin(clamp(p / 0.14, 0.0, 1.0) * 3.14159265) * activeMask;' + #10 +
    '  outCol += vec3(0.92, 0.97, 1.0) * centerImpact * 0.85;' + #10 +
    '  vec3 colA0 = texture(u_texA, coverUv(v_uv, u_res, u_texResA)).rgb;' + #10 +
    '  outCol = mix(outCol, colA0, 1.0 - smoothstep(0.0, 0.015, p));' + #10 +
    '  outCol = mix(outCol, colB, smoothstep(0.96, 1.0, p));' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_TEMPORAL_VORTEX_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '  float p = clamp(u_progress, 0.0, 1.0);' + #10 +
    '  float activeMask = smoothstep(0.0, 0.04, p) * (1.0 - smoothstep(0.96, 1.0, p));' + #10 +
    '  float bell = pow(sin(p * 3.14159265), 1.35);' + #10 +
    '' + #10 +
    '  vec2 d = (v_uv - 0.5) * vec2(aspect, 1.0);' + #10 +
    '  float r = length(d);' + #10 +
    '  float ang = atan(d.y, d.x);' + #10 +
    '  vec2 radDir = d / max(r, 0.0001);' + #10 +
    '' + #10 +
    '  // Fase 1: risucchio iperbolico e torsione dello sfondo uscente verso il centro' + #10 +
    '  float pinchA = pow(clamp(p * 1.18, 0.0, 1.0), 1.65);' + #10 +
    '  float rippleA = (fbm(vec2(ang * 2.4 - u_time * 0.7, r * 4.2 - p * 3.5)) - 0.5) * 0.22 * activeMask;' + #10 +
    '  float twistA = (pinchA * 2.95 + rippleA) / (0.26 + r * 1.30);' + #10 +
    '  float rA = r * (1.0 + pinchA * (0.82 + 0.55 * exp(-r * 2.4)));' + #10 +
    '  vec2 warpedA = vec2(cos(ang + twistA), sin(ang + twistA)) * rA;' + #10 +
    '  vec2 uvBaseA = vec2(warpedA.x / aspect, warpedA.y) + 0.5;' + #10 +
    '' + #10 +
    '  // Fase 2: espansione e srotolamento fluido del nuovo sfondo dal nucleo warp' + #10 +
    '  float unwindB = pow(clamp((1.0 - p) * 1.18, 0.0, 1.0), 1.65);' + #10 +
    '  float twistB = -unwindB * 2.55 / (0.28 + r * 1.30);' + #10 +
    '  float rB = r * mix(1.0, 0.44 + 0.34 * r, unwindB);' + #10 +
    '  vec2 warpedB = vec2(cos(ang + twistB), sin(ang + twistB)) * rB;' + #10 +
    '  vec2 uvBaseB = vec2(warpedB.x / aspect, warpedB.y) + 0.5;' + #10 +
    '' + #10 +
    '  // Dispersione cromatica radiale da distorsione spazio-temporale' + #10 +
    '  float chroma = bell * (0.006 + 0.022 * min(r, 1.1)) * activeMask;' + #10 +
    '  vec2 cShift = vec2(radDir.x / aspect, radDir.y) * chroma;' + #10 +
    '' + #10 +
    '  vec3 colA = vec3(' + #10 +
    '    texture(u_texA, coverUv(clamp(uvBaseA + cShift, 0.0, 1.0), u_res, u_texResA)).r,' + #10 +
    '    texture(u_texA, coverUv(clamp(uvBaseA, 0.0, 1.0), u_res, u_texResA)).g,' + #10 +
    '    texture(u_texA, coverUv(clamp(uvBaseA - cShift, 0.0, 1.0), u_res, u_texResA)).b' + #10 +
    '  );' + #10 +
    '  vec3 colB = vec3(' + #10 +
    '    texture(u_texB, coverUv(clamp(uvBaseB + cShift * 0.75, 0.0, 1.0), u_res, u_texResB)).r,' + #10 +
    '    texture(u_texB, coverUv(clamp(uvBaseB, 0.0, 1.0), u_res, u_texResB)).g,' + #10 +
    '    texture(u_texB, coverUv(clamp(uvBaseB - cShift * 0.75, 0.0, 1.0), u_res, u_texResB)).b' + #10 +
    '  );' + #10 +
    '' + #10 +
    '  // Fronte radiale dell''orizzonte gravitazionale con lieve ondulazione organica' + #10 +
    '  float waveField = r + (fbm(d * 4.5 + vec2(u_time * 0.35, -u_time * 0.25)) - 0.5) * 0.14;' + #10 +
    '  float horizon = mix(-0.16, 1.28, smoothstep(0.06, 0.94, p));' + #10 +
    '  float delta = waveField - horizon;' + #10 +
    '  float reveal = 1.0 - smoothstep(-0.14, 0.14, delta);' + #10 +
    '  reveal = mix(reveal, smoothstep(0.32, 0.68, p), 0.22 * bell);' + #10 +
    '' + #10 +
    '  vec3 outCol = mix(colA, colB, clamp(reveal, 0.0, 1.0));' + #10 +
    '' + #10 +
    '  // Anello luminoso di lensing e scie stellari radiali al picco del warp' + #10 +
    '  float lensRing = exp(-pow(delta / 0.085, 2.0)) * activeMask;' + #10 +
    '  float streakNoise = noise2D(vec2(ang * 16.0, r * 3.5 - p * 9.0));' + #10 +
    '  float warpStreaks = pow(streakNoise, 4.0) * smoothstep(0.06, 0.72, r) * bell * activeMask;' + #10 +
    '  vec3 warpTint = mix(vec3(0.30, 0.76, 1.0), vec3(0.76, 0.52, 1.0), smoothstep(0.0, 1.0, r));' + #10 +
    '  outCol += warpTint * (lensRing * 0.42 + warpStreaks * 0.68);' + #10 +
    '' + #10 +
    '  outCol = mix(outCol, texture(u_texA, coverUv(v_uv, u_res, u_texResA)).rgb, 1.0 - smoothstep(0.0, 0.025, p));' + #10 +
    '  outCol = mix(outCol, texture(u_texB, coverUv(v_uv, u_res, u_texResB)).rgb, smoothstep(0.975, 1.0, p));' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_DUNE_DRIFT_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float sandDetachField(vec2 uv, float aspect) {' + #10 +
    '  vec2 p = vec2(uv.x * aspect, uv.y);' + #10 +
    '  float sweep = uv.x * 0.74 + (1.0 - uv.y) * 0.26;' + #10 +
    '  float dune = (fbm(p * 4.2 + vec2(1.4, -2.1)) - 0.5) * 0.24;' + #10 +
    '  float micro = (noise2D(p * 26.0) - 0.5) * 0.11;' + #10 +
    '  vec2 grainCell = floor(uv * vec2(220.0 * aspect, 220.0));' + #10 +
    '  float sparkle = (hash21(grainCell) - 0.5) * 0.14;' + #10 +
    '  return clamp(sweep * 0.68 + 0.06 + dune + micro + sparkle, 0.02, 0.84);' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '  float p = clamp(u_progress, 0.0, 1.0);' + #10 +
    '  float activeMask = smoothstep(0.0, 0.03, p) * (1.0 - smoothstep(0.96, 1.0, p));' + #10 +
    '' + #10 +
    '  vec2 uvA0 = coverUv(v_uv, u_res, u_texResA);' + #10 +
    '  vec2 uvB0 = coverUv(v_uv, u_res, u_texResB);' + #10 +
    '  vec3 colA0 = texture(u_texA, uvA0).rgb;' + #10 +
    '  vec3 colB0 = texture(u_texB, uvB0).rgb;' + #10 +
    '' + #10 +
    '  float detachHere = sandDetachField(v_uv, aspect);' + #10 +
    '  float intactDelta = detachHere - p;' + #10 +
    '' + #10 +
    '  // Lieve tremolio sabbioso sul margine appena prima che i granelli si stacchino' + #10 +
    '  float tremor = (1.0 - smoothstep(0.0, 0.075, intactDelta)) * step(0.0, intactDelta) * activeMask;' + #10 +
    '  vec2 tremorOff = vec2(' + #10 +
    '    hash21(floor(v_uv * vec2(240.0 * aspect, 240.0)) + floor(u_time * 18.0)) - 0.5,' + #10 +
    '    hash21(floor(v_uv * vec2(240.0 * aspect, 240.0)) + 17.3) - 0.5' + #10 +
    '  ) * 0.0045 * tremor;' + #10 +
    '  vec3 intactA = texture(u_texA, coverUv(clamp(v_uv + tremorOff, 0.0, 1.0), u_res, u_texResA)).rgb;' + #10 +
    '' + #10 +
    '  float erodedMask = 1.0 - smoothstep(-0.014, 0.014, intactDelta);' + #10 +
    '  vec3 outCol = mix(intactA, colB0, erodedMask);' + #10 +
    '' + #10 +
    '  // Scia di granelli di sabbia trasportati dal vento sopra il nuovo sfondo (6 strati advected)' + #10 +
    '  if (activeMask > 0.001) {' + #10 +
    '    vec2 grainGrid = vec2(235.0 * aspect, 235.0);' + #10 +
    '    vec3 sandAccum = vec3(0.0);' + #10 +
    '    float sandAlpha = 0.0;' + #10 +
    '' + #10 +
    '    for (int k = 1; k <= 6; k++) {' + #10 +
    '      float fk = float(k);' + #10 +
    '      float dt = fk * 0.048;' + #10 +
    '      float gust = pow(dt * 3.1, 1.42) * 0.14;' + #10 +
    '      float eddy = (fbm(vec2(v_uv.x * aspect, v_uv.y) * 5.2 + vec2(-u_time * 0.75 + fk * 1.3, fk * 0.7)) - 0.5);' + #10 +
    '      vec2 windOff = vec2(' + #10 +
    '        gust * (1.05 + 0.35 * eddy),' + #10 +
    '        -gust * 0.24 + eddy * 0.048 * dt * 8.0 + sin(v_uv.x * 11.0 + fk * 1.7 - u_time * 2.2) * 0.014 * dt * 7.0' + #10 +
    '      );' + #10 +
    '' + #10 +
    '      vec2 srcUv = v_uv - windOff;' + #10 +
    '      if (srcUv.x < 0.0 || srcUv.x > 1.0 || srcUv.y < 0.0 || srcUv.y > 1.0) continue;' + #10 +
    '' + #10 +
    '      vec2 cell = floor(srcUv * grainGrid);' + #10 +
    '      vec2 cellFrac = fract(srcUv * grainGrid) - 0.5;' + #10 +
    '      float rnd1 = hash21(cell + vec2(fk * 13.7, 5.1));' + #10 +
    '      float rnd2 = hash21(cell + vec2(41.3, fk * 9.2));' + #10 +
    '' + #10 +
    '      float srcDetach = sandDetachField(srcUv, aspect);' + #10 +
    '      float age = p - srcDetach;' + #10 +
    '      float lifeMatch = exp(-pow((age - dt) / 0.044, 2.0)) * step(0.0, age) * (1.0 - smoothstep(0.04, 0.32, age));' + #10 +
    '' + #10 +
    '      // Densita'' e forma dei granelli: piu'' fitti vicino al fronte, piu'' sparsi lontano' + #10 +
    '      float grainRadius = mix(0.46, 0.26, fk / 6.0) * (0.65 + 0.55 * rnd1);' + #10 +
    '      float grainDot = 1.0 - smoothstep(grainRadius * 0.25, max(grainRadius, 0.0001), length(cellFrac));' + #10 +
    '      float sparsity = step(mix(0.18, 0.56, fk / 6.0), rnd2);' + #10 +
    '      float w = lifeMatch * grainDot * sparsity * (1.0 - fk * 0.11);' + #10 +
    '' + #10 +
    '      if (w > 0.01) {' + #10 +
    '        vec3 grainCol = texture(u_texA, coverUv(srcUv, u_res, u_texResA)).rgb;' + #10 +
    '        // Leggero riflesso dorato del sole sui granelli sollevati' + #10 +
    '        vec3 sunRim = mix(grainCol, vec3(0.96, 0.84, 0.60), 0.26 * rnd1);' + #10 +
    '        sandAccum += sunRim * w;' + #10 +
    '        sandAlpha += w;' + #10 +
    '      }' + #10 +
    '    }' + #10 +
    '' + #10 +
    '    if (sandAlpha > 0.001) {' + #10 +
    '      vec3 avgSand = sandAccum / sandAlpha;' + #10 +
    '      float coverAmt = clamp(sandAlpha * 0.92, 0.0, 0.94) * activeMask;' + #10 +
    '      outCol = mix(outCol, avgSand, coverAmt);' + #10 +
    '    }' + #10 +
    '' + #10 +
    '    // Velatura atmosferica di pulviscolo dorato sul fronte di erosione' + #10 +
    '    float dustFront = exp(-pow((intactDelta + 0.05) / 0.09, 2.0)) * activeMask;' + #10 +
    '    float dustStreak = fbm(vec2(v_uv.x * aspect * 6.0 - u_time * 1.4, v_uv.y * 12.0));' + #10 +
    '    outCol += vec3(0.92, 0.78, 0.54) * dustFront * dustStreak * 0.16;' + #10 +
    '  }' + #10 +
    '' + #10 +
    '  outCol = mix(outCol, colA0, 1.0 - smoothstep(0.0, 0.02, p));' + #10 +
    '  outCol = mix(outCol, colB0, smoothstep(0.98, 1.0, p));' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_ATELIER_LOUVERS_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float p = clamp(u_progress, 0.0, 1.0);' + #10 +
    '  float activeMask = smoothstep(0.0, 0.025, p) * (1.0 - smoothstep(0.975, 1.0, p));' + #10 +
    '' + #10 +
    '  vec2 uvA0 = coverUv(v_uv, u_res, u_texResA);' + #10 +
    '  vec2 uvB0 = coverUv(v_uv, u_res, u_texResB);' + #10 +
    '  vec3 colA0 = texture(u_texA, uvA0).rgb;' + #10 +
    '  vec3 colB0 = texture(u_texB, uvB0).rgb;' + #10 +
    '' + #10 +
    '  float slats = 12.0;' + #10 +
    '  float xScaled = v_uv.x * slats;' + #10 +
    '  float idx = clamp(floor(xScaled), 0.0, slats - 1.0);' + #10 +
    '  float lx = fract(xScaled) - 0.5;' + #10 +
    '' + #10 +
    '  // Onda coreografata da sinistra a destra con accelerazione fluida' + #10 +
    '  float slatFrac = idx / max(slats - 1.0, 1.0);' + #10 +
    '  float startT = slatFrac * 0.44;' + #10 +
    '  float localT = clamp((p - startT) / 0.56, 0.0, 1.0);' + #10 +
    '  float ease = localT * localT * (3.0 - 2.0 * localT);' + #10 +
    '' + #10 +
    '  float theta = ease * 3.14159265;' + #10 +
    '  float cosT = cos(theta);' + #10 +
    '  float sinT = sin(theta);' + #10 +
    '  float absCos = abs(cosT);' + #10 +
    '  float isTurning = sinT * activeMask;' + #10 +
    '' + #10 +
    '  // Sfondo architettonico scuro dello studio dietro le lamelle in rotazione' + #10 +
    '  float studioGrad = 0.042 + 0.028 * (1.0 - abs(v_uv.y - 0.45));' + #10 +
    '  vec3 studioBg = vec3(studioGrad, studioGrad * 1.06, studioGrad * 1.18);' + #10 +
    '  // Ombra morbida proiettata dalla lamella che ruota nello spazio retrostante' + #10 +
    '  float recessShadow = (1.0 - smoothstep(0.06, 0.48, abs(lx))) * isTurning * 0.45;' + #10 +
    '  studioBg *= (1.0 - recessShadow);' + #10 +
    '' + #10 +
    '  vec3 outCol = studioBg;' + #10 +
    '  float halfWidth = 0.5 * absCos;' + #10 +
    '' + #10 +
    '  // Spessore fisico del bordo anodizzato della lamella quando passa per i 90 gradi' + #10 +
    '  float edgeThickness = 0.032 * isTurning;' + #10 +
    '  if (abs(lx) <= halfWidth + edgeThickness) {' + #10 +
    '    if (abs(lx) <= halfWidth && absCos > 0.015) {' + #10 +
    '      float srcLx = lx / absCos;' + #10 +
    '      bool showBack = cosT < 0.0;' + #10 +
    '      float zDepth = (showBack ? -srcLx : srcLx) * sinT;' + #10 +
    '      // Prospettiva 3D verticale: il lato che ruota verso l''osservatore si ingrandisce leggermente' + #10 +
    '      float perspY = 1.0 + zDepth * 0.14 * activeMask;' + #10 +
    '      float sampleY = (v_uv.y - 0.5) / perspY + 0.5;' + #10 +
    '' + #10 +
    '      if (sampleY >= 0.0 && sampleY <= 1.0) {' + #10 +
    '        float sampleX = clamp((idx + 0.5 + srcLx) / slats, 0.0, 1.0);' + #10 +
    '        vec2 slatUv = vec2(sampleX, sampleY);' + #10 +
    '' + #10 +
    '        vec3 faceCol = showBack' + #10 +
    '          ? texture(u_texB, coverUv(slatUv, u_res, u_texResB)).rgb' + #10 +
    '          : texture(u_texA, coverUv(slatUv, u_res, u_texResA)).rgb;' + #10 +
    '' + #10 +
    '        // Illuminazione morbida da softbox da studio + riflesso speculare sulla stampa lucida' + #10 +
    '        float directional = mix(1.0, 0.72 + 0.28 * absCos + 0.14 * zDepth, isTurning);' + #10 +
    '        float softboxSweep = pow(max(0.0, sinT * (1.0 - abs(srcLx * 1.55))), 2.6) * 0.22 * activeMask;' + #10 +
    '        faceCol = faceCol * directional + vec3(0.96, 0.97, 1.0) * softboxSweep;' + #10 +
    '' + #10 +
    '        // Sottile filetto di cornice da galleria sui bordi della lamella mentre gira' + #10 +
    '        float edgeBevel = smoothstep(0.455, 0.495, abs(srcLx)) * isTurning;' + #10 +
    '        faceCol = mix(faceCol, vec3(0.14, 0.16, 0.19), edgeBevel * 0.65);' + #10 +
    '' + #10 +
    '        // Antialiasing morbido lungo il bordo esterno della lamella' + #10 +
    '        float aa = 1.0 - smoothstep(max(halfWidth - 0.018, 0.0), max(halfWidth, 0.0001), abs(lx));' + #10 +
    '        outCol = mix(studioBg, faceCol, mix(1.0, aa, isTurning));' + #10 +
    '      }' + #10 +
    '    } else if (isTurning > 0.05) {' + #10 +
    '      // Profilo laterale metallico satinato della lamella a taglio' + #10 +
    '      float rim = 1.0 - abs(lx) / max(halfWidth + edgeThickness, 0.001);' + #10 +
    '      outCol = mix(vec3(0.14, 0.16, 0.20), vec3(0.42, 0.46, 0.52), clamp(rim, 0.0, 1.0));' + #10 +
    '    }' + #10 +
    '  }' + #10 +
    '' + #10 +
    '  // Giunzione sottilissima tra le lamelle durante la coreografia, completamente assente a 0 e 1' + #10 +
    '  float seamLine = smoothstep(0.492, 0.5, abs(lx)) * (1.0 - isTurning) * activeMask * 0.22;' + #10 +
    '  outCol *= (1.0 - seamLine);' + #10 +
    '' + #10 +
    '  outCol = mix(outCol, colA0, 1.0 - smoothstep(0.0, 0.015, p));' + #10 +
    '  outCol = mix(outCol, colB0, smoothstep(0.985, 1.0, p));' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_FLIP_TILES_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float p = clamp(u_progress, 0.0, 1.0);' + #10 +
    '  float activeMask = smoothstep(0.0, 0.02, p) * (1.0 - smoothstep(0.98, 1.0, p));' + #10 +
    '' + #10 +
    '  vec2 uvA0 = coverUv(v_uv, u_res, u_texResA);' + #10 +
    '  vec2 uvB0 = coverUv(v_uv, u_res, u_texResB);' + #10 +
    '  vec3 colA0 = texture(u_texA, uvA0).rgb;' + #10 +
    '  vec3 colB0 = texture(u_texB, uvB0).rgb;' + #10 +
    '' + #10 +
    '  vec2 grid = vec2(16.0, 10.0);' + #10 +
    '  vec2 scaled = v_uv * grid;' + #10 +
    '  vec2 cid = clamp(floor(scaled), vec2(0.0), grid - 1.0);' + #10 +
    '  vec2 lc = fract(scaled) - 0.5;' + #10 +
    '' + #10 +
    '  // Ordine casuale per ogni singola tessera della griglia 16x10' + #10 +
    '  float rndOrder = hash21(cid + vec2(19.7, 43.1));' + #10 +
    '  float dir = hash21(cid + vec2(91.3, 12.7)) > 0.5 ? 1.0 : -1.0;' + #10 +
    '' + #10 +
    '  float flipDur = 0.24;' + #10 +
    '  float startT = rndOrder * (1.0 - flipDur);' + #10 +
    '  float localT = clamp((p - startT) / flipDur, 0.0, 1.0);' + #10 +
    '  float ease = localT * localT * (3.0 - 2.0 * localT);' + #10 +
    '' + #10 +
    '  float theta = ease * 3.14159265;' + #10 +
    '  float cosT = cos(theta);' + #10 +
    '  float sinT = sin(theta);' + #10 +
    '  float absCos = abs(cosT);' + #10 +
    '  float isTurning = sinT * activeMask;' + #10 +
    '' + #10 +
    '  // Alloggiamento scuro dietro la tessera mentre ruota sul proprio asse' + #10 +
    '  vec3 socketBg = vec3(0.035, 0.04, 0.052) * (1.0 - (1.0 - smoothstep(0.05, 0.48, max(abs(lc.x), abs(lc.y)))) * 0.45 * isTurning);' + #10 +
    '  vec3 outCol = socketBg;' + #10 +
    '' + #10 +
    '  float halfW = 0.5 * absCos;' + #10 +
    '  float edgeThick = 0.045 * isTurning;' + #10 +
    '' + #10 +
    '  if (abs(lc.x) <= halfW + edgeThick) {' + #10 +
    '    if (abs(lc.x) <= halfW && absCos > 0.02) {' + #10 +
    '      float srcX = lc.x / absCos;' + #10 +
    '      bool showBack = cosT < 0.0;' + #10 +
    '      float zDepth = (showBack ? -srcX : srcX) * sinT * dir;' + #10 +
    '      // Prospettiva 3D verticale della tessera che gira su se stessa' + #10 +
    '      float perspY = 1.0 + zDepth * 0.18 * activeMask;' + #10 +
    '      float srcY = lc.y / perspY;' + #10 +
    '' + #10 +
    '      if (abs(srcY) <= 0.5) {' + #10 +
    '        vec2 tileUv = clamp((cid + 0.5 + vec2(srcX, srcY)) / grid, 0.0, 1.0);' + #10 +
    '' + #10 +
    '        vec3 faceCol = showBack' + #10 +
    '          ? texture(u_texB, coverUv(tileUv, u_res, u_texResB)).rgb' + #10 +
    '          : texture(u_texA, coverUv(tileUv, u_res, u_texResA)).rgb;' + #10 +
    '' + #10 +
    '        // Ombreggiatura 3D e riflesso speculare mentre la tessera gira' + #10 +
    '        float shade = mix(1.0, 0.70 + 0.30 * absCos + 0.16 * zDepth, isTurning);' + #10 +
    '        float sheen = pow(max(0.0, sinT * (1.0 - abs(srcX * 1.5))), 2.8) * 0.24 * activeMask;' + #10 +
    '        faceCol = faceCol * shade + vec3(0.95, 0.97, 1.0) * sheen;' + #10 +
    '' + #10 +
    '        // Sottile smusso sui 4 lati della tessera durante la rotazione' + #10 +
    '        float border = smoothstep(0.43, 0.495, max(abs(srcX), abs(srcY))) * isTurning;' + #10 +
    '        faceCol = mix(faceCol, vec3(0.16, 0.18, 0.22), border * 0.58);' + #10 +
    '' + #10 +
    '        float aa = 1.0 - smoothstep(max(halfW - 0.025, 0.0), max(halfW, 0.0001), abs(lc.x));' + #10 +
    '        outCol = mix(socketBg, faceCol, mix(1.0, aa, isTurning));' + #10 +
    '      }' + #10 +
    '    } else if (isTurning > 0.05) {' + #10 +
    '      // Spessore laterale della tessera vista di taglio a 90 gradi' + #10 +
    '      float rim = 1.0 - abs(lc.x) / max(halfW + edgeThick, 0.001);' + #10 +
    '      outCol = mix(vec3(0.14, 0.16, 0.21), vec3(0.46, 0.50, 0.58), clamp(rim, 0.0, 1.0));' + #10 +
    '    }' + #10 +
    '  }' + #10 +
    '' + #10 +
    '  // Reticolo leggerissimo durante la transizione, completamente invisibile a inizio e fine' + #10 +
    '  float gridSeam = smoothstep(0.475, 0.5, max(abs(lc.x), abs(lc.y))) * (1.0 - isTurning) * activeMask * 0.18;' + #10 +
    '  outCol *= (1.0 - gridSeam);' + #10 +
    '' + #10 +
    '  outCol = mix(outCol, colA0, 1.0 - smoothstep(0.0, 0.015, p));' + #10 +
    '  outCol = mix(outCol, colB0, smoothstep(0.985, 1.0, p));' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_MOSAIC_OVERLAY_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float mosaicBoxSdf(vec2 p, vec2 halfSize, float radius) {' + #10 +
    '  vec2 q = abs(p) - (halfSize - vec2(radius));' + #10 +
    '  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '  float p = clamp(u_progress, 0.0, 1.0);' + #10 +
    '  float activeMask = smoothstep(0.0, 0.03, p) * (1.0 - smoothstep(0.96, 1.0, p));' + #10 +
    '' + #10 +
    '  vec2 uvA0 = coverUv(v_uv, u_res, u_texResA);' + #10 +
    '  vec2 uvB0 = coverUv(v_uv, u_res, u_texResB);' + #10 +
    '  vec3 colA0 = texture(u_texA, uvA0).rgb;' + #10 +
    '  vec3 colB0 = texture(u_texB, uvB0).rgb;' + #10 +
    '' + #10 +
    '  // Griglia di tessere mosaico proporzionate allo schermo con posa sfalsata a mattoncino' + #10 +
    '  vec2 grid = vec2(max(12.0, floor(11.0 * aspect + 0.5)), 11.0);' + #10 +
    '  float rowIdx = floor(v_uv.y * grid.y);' + #10 +
    '  float rowStagger = 0.35 * mod(rowIdx, 2.0);' + #10 +
    '  vec2 baseCell = vec2(floor(v_uv.x * grid.x - rowStagger), rowIdx);' + #10 +
    '' + #10 +
    '  // Le fughe del mosaico restano visibili durante la composizione e svaniscono a completamento' + #10 +
    '  float groutLife = smoothstep(0.0, 0.04, p) * (1.0 - smoothstep(0.80, 0.97, p));' + #10 +
    '' + #10 +
    '  bool hasTile = false;' + #10 +
    '  float bestZ = -99.0;' + #10 +
    '  vec2 bestSampleUv = uvB0;' + #10 +
    '  vec2 bestLocal = vec2(0.0);' + #10 +
    '  float bestSdf = 1.0;' + #10 +
    '  float bestLocalT = 1.0;' + #10 +
    '  float dropShadow = 0.0;' + #10 +
    '  float placedMask = 0.0;' + #10 +
    '' + #10 +
    '  for (int dy = -1; dy <= 1; dy++) {' + #10 +
    '    for (int dx = -1; dx <= 1; dx++) {' + #10 +
    '      float ry = baseCell.y + float(dy);' + #10 +
    '      if (ry < 0.0 || ry >= grid.y) continue;' + #10 +
    '      float stag = 0.35 * mod(ry, 2.0);' + #10 +
    '      float cx = baseCell.x + float(dx);' + #10 +
    '      if (cx < -1.0 || cx > grid.x) continue;' + #10 +
    '' + #10 +
    '      vec2 cid = vec2(cx, ry);' + #10 +
    '      vec2 centerGrid = vec2(cx + stag + 0.5, ry + 0.5);' + #10 +
    '' + #10 +
    '      // Ordine organico misto: cluster casuali + lieve progressione radiale' + #10 +
    '      float rnd1 = hash21(cid + vec2(13.7, 29.3));' + #10 +
    '      float rnd2 = hash21(cid + vec2(57.1, 7.9));' + #10 +
    '      float rnd3 = hash21(cid + vec2(3.4, 83.2));' + #10 +
    '      float radialBias = length((centerGrid / grid) - 0.5) * 0.24;' + #10 +
    '      float startT = clamp(rnd1 * 0.56 + radialBias, 0.0, 0.72);' + #10 +
    '      float landDur = 0.20;' + #10 +
    '      float localT = clamp((p - startT) / landDur, 0.0, 1.0);' + #10 +
    '      if (localT <= 0.0) continue;' + #10 +
    '' + #10 +
    '      // Curva di atterraggio morbida con lieve assestamento' + #10 +
    '      float ease = 1.0 - pow(1.0 - localT, 3.0);' + #10 +
    '      float scale = mix(1.42, 1.0, ease);' + #10 +
    '      vec2 drift = vec2((rnd2 - 0.5) * 0.38, -0.34 - rnd3 * 0.20) * (1.0 - ease);' + #10 +
    '      float tilt = (rnd2 - 0.5) * 0.36 * (1.0 - ease);' + #10 +
    '' + #10 +
    '      vec2 curQ = v_uv * grid;' + #10 +
    '      vec2 rel = (curQ - (centerGrid + drift)) / scale;' + #10 +
    '      float cs = cos(-tilt);' + #10 +
    '      float sn = sin(-tilt);' + #10 +
    '      vec2 rotRel = vec2(rel.x * cs - rel.y * sn, rel.x * sn + rel.y * cs);' + #10 +
    '' + #10 +
    '      // Ombra portata dalla tessera in volo sull''immagine sottostante' + #10 +
    '      vec2 shRel = (curQ - (centerGrid + drift + vec2(0.08, 0.11) * (1.0 - ease))) / scale;' + #10 +
    '      vec2 rotSh = vec2(shRel.x * cs - shRel.y * sn, shRel.x * sn + shRel.y * cs);' + #10 +
    '      float shD = mosaicBoxSdf(rotSh, vec2(0.49), 0.08);' + #10 +
    '      dropShadow = max(dropShadow, (1.0 - smoothstep(-0.04, 0.14, shD)) * (1.0 - ease * 0.80) * 0.55);' + #10 +
    '' + #10 +
    '      float groutGap = 0.036 * groutLife;' + #10 +
    '      float tileHalf = 0.5 - groutGap;' + #10 +
    '      float tileCorner = 0.075 * groutLife;' + #10 +
    '      float d = mosaicBoxSdf(rotRel, vec2(tileHalf), tileCorner);' + #10 +
    '' + #10 +
    '      // Copertura piena della cella gia'' posata per evitare micro-fessure' + #10 +
    '      if (localT >= 0.99) {' + #10 +
    '        vec2 staticRel = curQ - centerGrid;' + #10 +
    '        if (abs(staticRel.x) <= 0.505 && abs(staticRel.y) <= 0.505) {' + #10 +
    '          placedMask = 1.0;' + #10 +
    '        }' + #10 +
    '      }' + #10 +
    '' + #10 +
    '      if (d <= 0.012) {' + #10 +
    '        // Le tessere ancora in volo si sovrappongono a quelle gia'' posate' + #10 +
    '        float zOrder = (localT < 0.999) ? (2.0 + localT + rnd1 * 0.05) : (1.0 + rnd1 * 0.01);' + #10 +
    '        if (!hasTile || zOrder > bestZ) {' + #10 +
    '          hasTile = true;' + #10 +
    '          bestZ = zOrder;' + #10 +
    '          bestLocal = rotRel;' + #10 +
    '          bestSdf = d;' + #10 +
    '          bestLocalT = localT;' + #10 +
    '          vec2 sampleGridUv = clamp((centerGrid + rotRel) / grid, 0.0, 1.0);' + #10 +
    '          bestSampleUv = coverUv(sampleGridUv, u_res, u_texResB);' + #10 +
    '        }' + #10 +
    '      }' + #10 +
    '    }' + #10 +
    '  }' + #10 +
    '' + #10 +
    '  // Vecchio sfondo con ombra morbida e malta scura tra le tessere gia'' posate' + #10 +
    '  vec3 bgCol = colA0 * (1.0 - dropShadow);' + #10 +
    '  vec3 groutCol = mix(colB0 * 0.34, vec3(0.09, 0.095, 0.11), 0.55);' + #10 +
    '  vec3 outCol = mix(bgCol, groutCol, placedMask * groutLife);' + #10 +
    '' + #10 +
    '  if (hasTile) {' + #10 +
    '    vec3 tileCol = texture(u_texB, bestSampleUv).rgb;' + #10 +
    '' + #10 +
    '    // Smusso ceramico 3D: luce calda in alto a sinistra, ombra sul bordo in basso a destra' + #10 +
    '    float rimMask = smoothstep(-0.085, -0.008, bestSdf) * groutLife;' + #10 +
    '    float bevelLight = clamp((-bestLocal.x - bestLocal.y) * 1.4, -1.0, 1.0);' + #10 +
    '    tileCol += vec3(0.18, 0.17, 0.15) * max(bevelLight, 0.0) * rimMask * 0.75;' + #10 +
    '    tileCol *= (1.0 - max(-bevelLight, 0.0) * rimMask * 0.34);' + #10 +
    '' + #10 +
    '    // Piccolo lampo lucido al momento della posa della tessera' + #10 +
    '    float landFlash = sin(bestLocalT * 3.14159265) * (1.0 - step(0.99, bestLocalT)) * 0.12;' + #10 +
    '    tileCol += vec3(0.95, 0.93, 0.88) * landFlash;' + #10 +
    '' + #10 +
    '    float aa = 1.0 - smoothstep(-0.012, 0.012, bestSdf);' + #10 +
    '    outCol = mix(outCol, tileCol, aa);' + #10 +
    '  }' + #10 +
    '' + #10 +
    '  // Dissolvenza finale delle fughe per lasciare il nuovo sfondo nitido e pulito' + #10 +
    '  outCol = mix(outCol, colA0, 1.0 - smoothstep(0.0, 0.015, p));' + #10 +
    '  outCol = mix(outCol, colB0, smoothstep(0.90, 0.985, p));' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_FLUID_MORPH_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float morphLum(vec3 c) {' + #10 +
    '  return dot(c, vec3(0.2126, 0.7152, 0.0722));' + #10 +
    '}' + #10 +
    '' + #10 +
    'vec2 sampleMorphGrad(sampler2D tex, vec2 uv, vec2 screenRes, vec2 texRes, float stepSize) {' + #10 +
    '  vec2 dx = vec2(stepSize, 0.0);' + #10 +
    '  vec2 dy = vec2(0.0, stepSize);' + #10 +
    '  float lR = morphLum(texture(tex, coverUv(clamp(uv + dx, 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float lL = morphLum(texture(tex, coverUv(clamp(uv - dx, 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float lD = morphLum(texture(tex, coverUv(clamp(uv + dy, 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float lU = morphLum(texture(tex, coverUv(clamp(uv - dy, 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  return vec2(lR - lL, lD - lU);' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float p = clamp(u_progress, 0.0, 1.0);' + #10 +
    '  float ease = p * p * (3.0 - 2.0 * p);' + #10 +
    '  float bell = sin(ease * 3.14159265);' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '' + #10 +
    '  vec2 uvA0 = coverUv(v_uv, u_res, u_texResA);' + #10 +
    '  vec2 uvB0 = coverUv(v_uv, u_res, u_texResB);' + #10 +
    '  vec3 colA0 = texture(u_texA, uvA0).rgb;' + #10 +
    '  vec3 colB0 = texture(u_texB, uvB0).rgb;' + #10 +
    '' + #10 +
    '  float lumA = morphLum(colA0);' + #10 +
    '  float lumB = morphLum(colB0);' + #10 +
    '' + #10 +
    '  // Doppio gradiente multi-scala per guidare il morph lungo i contorni reali di A e B' + #10 +
    '  vec2 gradA = sampleMorphGrad(u_texA, v_uv, u_res, u_texResA, 0.018) * 0.65 +' + #10 +
    '               sampleMorphGrad(u_texA, v_uv, u_res, u_texResA, 0.006) * 0.35;' + #10 +
    '  vec2 gradB = sampleMorphGrad(u_texB, v_uv, u_res, u_texResB, 0.018) * 0.65 +' + #10 +
    '               sampleMorphGrad(u_texB, v_uv, u_res, u_texResB, 0.006) * 0.35;' + #10 +
    '' + #10 +
    '  // Lieve flusso organico coerente per rendere fluido il trascinamento delle masse' + #10 +
    '  vec2 nCoord = vec2(v_uv.x * aspect, v_uv.y) * 2.6;' + #10 +
    '  vec2 organic = vec2(' + #10 +
    '    fbm(nCoord + vec2(1.7, u_time * 0.06)) - 0.5,' + #10 +
    '    fbm(nCoord + vec2(8.3, -u_time * 0.06)) - 0.5' + #10 +
    '  );' + #10 +
    '' + #10 +
    '  // Attenuazione ai bordi per evitare artefatti sul perimetro dello schermo' + #10 +
    '  vec2 edgeFade = smoothstep(0.0, 0.09, v_uv) * smoothstep(0.0, 0.09, 1.0 - v_uv);' + #10 +
    '  float borderMask = edgeFade.x * edgeFade.y;' + #10 +
    '' + #10 +
    '  vec2 flowAtoB = (gradB * 0.145 + vec2(lumB - lumA, (lumA + lumB) * 0.5 - 0.5) * 0.042 + organic * 0.045) * borderMask;' + #10 +
    '  vec2 flowBtoA = (gradA * 0.145 + vec2(lumA - lumB, (lumB + lumA) * 0.5 - 0.5) * 0.042 - organic * 0.045) * borderMask;' + #10 +
    '' + #10 +
    '  // Leggero respiro prospettico sincronizzato al picco del morph' + #10 +
    '  vec2 centered = v_uv - 0.5;' + #10 +
    '  vec2 uvWarpedA = clamp(0.5 + centered * mix(1.0, 0.972, ease * bell) + flowAtoB * ease, 0.001, 0.999);' + #10 +
    '  vec2 uvWarpedB = clamp(0.5 + centered * mix(1.0, 0.972, (1.0 - ease) * bell) - flowBtoA * (1.0 - ease), 0.001, 0.999);' + #10 +
    '' + #10 +
    '  vec3 colA = texture(u_texA, coverUv(uvWarpedA, u_res, u_texResA)).rgb;' + #10 +
    '  vec3 colB = texture(u_texB, coverUv(uvWarpedB, u_res, u_texResB)).rgb;' + #10 +
    '' + #10 +
    '  // Fusione guidata dalla luminanza: le masse principali convergono prima del resto' + #10 +
    '  float structBias = (morphLum(colB) - morphLum(colA)) * 0.18 * bell;' + #10 +
    '  float blendT = clamp(ease + structBias, 0.0, 1.0);' + #10 +
    '  blendT = blendT * blendT * (3.0 - 2.0 * blendT);' + #10 +
    '' + #10 +
    '  vec3 outCol = mix(colA, colB, blendT);' + #10 +
    '  outCol = mix(outCol, colA0, 1.0 - smoothstep(0.0, 0.015, p));' + #10 +
    '  outCol = mix(outCol, colB0, smoothstep(0.985, 1.0, p));' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_MONO_MORPH_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float monoLum(vec3 c) {' + #10 +
    '  return dot(c, vec3(0.2126, 0.7152, 0.0722));' + #10 +
    '}' + #10 +
    '' + #10 +
    'vec2 sampleMonoGrad(sampler2D tex, vec2 uv, vec2 screenRes, vec2 texRes, float stepSize) {' + #10 +
    '  vec2 dx = vec2(stepSize, 0.0);' + #10 +
    '  vec2 dy = vec2(0.0, stepSize);' + #10 +
    '  float lR = monoLum(texture(tex, coverUv(clamp(uv + dx, 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float lL = monoLum(texture(tex, coverUv(clamp(uv - dx, 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float lD = monoLum(texture(tex, coverUv(clamp(uv + dy, 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float lU = monoLum(texture(tex, coverUv(clamp(uv - dy, 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  return vec2(lR - lL, lD - lU);' + #10 +
    '}' + #10 +
    '' + #10 +
    'vec3 filmicBW(vec3 col) {' + #10 +
    '  float l = monoLum(col);' + #10 +
    '  // Curva a S morbida in stile pellicola fotografica bianco e nero' + #10 +
    '  float curved = mix(l, l * l * (3.0 - 2.0 * l), 0.35);' + #10 +
    '  return vec3(curved);' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float p = clamp(u_progress, 0.0, 1.0);' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '' + #10 +
    '  vec2 uvA0 = coverUv(v_uv, u_res, u_texResA);' + #10 +
    '  vec2 uvB0 = coverUv(v_uv, u_res, u_texResB);' + #10 +
    '  vec3 colA0 = texture(u_texA, uvA0).rgb;' + #10 +
    '  vec3 colB0 = texture(u_texB, uvB0).rgb;' + #10 +
    '' + #10 +
    '  // 3 fasi raccordate: 0..0.30 desaturazione, 0.22..0.78 morph B&N, 0.70..1.00 ricolorazione' + #10 +
    '  float desatPhase = smoothstep(0.02, 0.28, p);' + #10 +
    '  float morphRaw = smoothstep(0.22, 0.78, p);' + #10 +
    '  float morphT = morphRaw * morphRaw * (3.0 - 2.0 * morphRaw);' + #10 +
    '  float morphBell = sin(morphT * 3.14159265);' + #10 +
    '  float recolorPhase = smoothstep(0.70, 0.98, p);' + #10 +
    '' + #10 +
    '  vec2 gradA = sampleMonoGrad(u_texA, v_uv, u_res, u_texResA, 0.018) * 0.65 +' + #10 +
    '               sampleMonoGrad(u_texA, v_uv, u_res, u_texResA, 0.006) * 0.35;' + #10 +
    '  vec2 gradB = sampleMonoGrad(u_texB, v_uv, u_res, u_texResB, 0.018) * 0.65 +' + #10 +
    '               sampleMonoGrad(u_texB, v_uv, u_res, u_texResB, 0.006) * 0.35;' + #10 +
    '' + #10 +
    '  vec2 nCoord = vec2(v_uv.x * aspect, v_uv.y) * 2.5;' + #10 +
    '  vec2 organic = vec2(' + #10 +
    '    fbm(nCoord + vec2(3.1, u_time * 0.05)) - 0.5,' + #10 +
    '    fbm(nCoord + vec2(9.7, -u_time * 0.05)) - 0.5' + #10 +
    '  );' + #10 +
    '' + #10 +
    '  vec2 edgeFade = smoothstep(0.0, 0.09, v_uv) * smoothstep(0.0, 0.09, 1.0 - v_uv);' + #10 +
    '  float borderMask = edgeFade.x * edgeFade.y;' + #10 +
    '' + #10 +
    '  float lumA0 = monoLum(colA0);' + #10 +
    '  float lumB0 = monoLum(colB0);' + #10 +
    '  vec2 flowA = (gradB * 0.14 + vec2(lumB0 - lumA0, (lumA0 + lumB0) * 0.5 - 0.5) * 0.04 + organic * 0.042) * borderMask;' + #10 +
    '  vec2 flowB = (gradA * 0.14 + vec2(lumA0 - lumB0, (lumB0 + lumA0) * 0.5 - 0.5) * 0.04 - organic * 0.042) * borderMask;' + #10 +
    '' + #10 +
    '  vec2 centered = v_uv - 0.5;' + #10 +
    '  vec2 uvWarpedA = clamp(0.5 + centered * mix(1.0, 0.975, morphT * morphBell) + flowA * morphT, 0.001, 0.999);' + #10 +
    '  vec2 uvWarpedB = clamp(0.5 + centered * mix(1.0, 0.975, (1.0 - morphT) * morphBell) - flowB * (1.0 - morphT), 0.001, 0.999);' + #10 +
    '' + #10 +
    '  vec3 colA = texture(u_texA, coverUv(uvWarpedA, u_res, u_texResA)).rgb;' + #10 +
    '  vec3 colB = texture(u_texB, coverUv(uvWarpedB, u_res, u_texResB)).rgb;' + #10 +
    '' + #10 +
    '  vec3 bwA = filmicBW(colA);' + #10 +
    '  vec3 bwB = filmicBW(colB);' + #10 +
    '' + #10 +
    '  // Fase 1: A passa progressivamente al bianco e nero' + #10 +
    '  vec3 styledA = mix(colA, bwA, desatPhase);' + #10 +
    '' + #10 +
    '  // Fase 3: B riacquista il colore con un''onda luminosa morbida dal centro e dalle luci' + #10 +
    '  float radial = length((v_uv - 0.5) * vec2(aspect, 1.0));' + #10 +
    '  float colorWave = clamp(recolorPhase * 1.28 - (1.0 - monoLum(colB)) * 0.16 - radial * 0.12, 0.0, 1.0);' + #10 +
    '  colorWave = smoothstep(0.0, 1.0, colorWave);' + #10 +
    '  vec3 styledB = mix(bwB, colB, colorWave);' + #10 +
    '' + #10 +
    '  // Fase 2: morph fluido nella zona monocromatica' + #10 +
    '  float structBias = (monoLum(colB) - monoLum(colA)) * 0.16 * morphBell;' + #10 +
    '  float blendT = clamp(morphT + structBias, 0.0, 1.0);' + #10 +
    '  blendT = blendT * blendT * (3.0 - 2.0 * blendT);' + #10 +
    '' + #10 +
    '  vec3 outCol = mix(styledA, styledB, blendT);' + #10 +
    '  outCol = mix(outCol, colA0, 1.0 - smoothstep(0.0, 0.015, p));' + #10 +
    '  outCol = mix(outCol, colB0, smoothstep(0.985, 1.0, p));' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_SKETCH_MORPH_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float sketchLum(vec3 c) {' + #10 +
    '  return dot(c, vec3(0.2126, 0.7152, 0.0722));' + #10 +
    '}' + #10 +
    '' + #10 +
    'float sampleSobelEdge(sampler2D tex, vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  vec2 px = vec2(1.35) / max(screenRes, vec2(320.0));' + #10 +
    '  float tl = sketchLum(texture(tex, coverUv(clamp(uv + vec2(-px.x, -px.y), 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float tc = sketchLum(texture(tex, coverUv(clamp(uv + vec2(0.0,   -px.y), 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float tr = sketchLum(texture(tex, coverUv(clamp(uv + vec2( px.x, -px.y), 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float ml = sketchLum(texture(tex, coverUv(clamp(uv + vec2(-px.x,  0.0 ), 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float mr = sketchLum(texture(tex, coverUv(clamp(uv + vec2( px.x,  0.0 ), 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float bl = sketchLum(texture(tex, coverUv(clamp(uv + vec2(-px.x,  px.y), 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float bc = sketchLum(texture(tex, coverUv(clamp(uv + vec2(0.0,    px.y), 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float br = sketchLum(texture(tex, coverUv(clamp(uv + vec2( px.x,  px.y), 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '' + #10 +
    '  float gx = -tl - 2.0 * ml - bl + tr + 2.0 * mr + br;' + #10 +
    '  float gy = -tl - 2.0 * tc - tr + bl + 2.0 * bc + br;' + #10 +
    '  return length(vec2(gx, gy));' + #10 +
    '}' + #10 +
    '' + #10 +
    'vec2 sampleSketchGrad(sampler2D tex, vec2 uv, vec2 screenRes, vec2 texRes, float stepSize) {' + #10 +
    '  vec2 dx = vec2(stepSize, 0.0);' + #10 +
    '  vec2 dy = vec2(0.0, stepSize);' + #10 +
    '  float lR = sketchLum(texture(tex, coverUv(clamp(uv + dx, 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float lL = sketchLum(texture(tex, coverUv(clamp(uv - dx, 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float lD = sketchLum(texture(tex, coverUv(clamp(uv + dy, 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  float lU = sketchLum(texture(tex, coverUv(clamp(uv - dy, 0.001, 0.999), screenRes, texRes)).rgb);' + #10 +
    '  return vec2(lR - lL, lD - lU);' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float p = clamp(u_progress, 0.0, 1.0);' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '' + #10 +
    '  vec2 uvA0 = coverUv(v_uv, u_res, u_texResA);' + #10 +
    '  vec2 uvB0 = coverUv(v_uv, u_res, u_texResB);' + #10 +
    '  vec3 colA0 = texture(u_texA, uvA0).rgb;' + #10 +
    '  vec3 colB0 = texture(u_texB, uvB0).rgb;' + #10 +
    '' + #10 +
    '  // Fasi: 0..0.30 riduzione a contorni 2 colori, 0.24..0.76 morph dei contorni, 0.70..1.00 ricolorazione' + #10 +
    '  float sketchIn = smoothstep(0.02, 0.28, p);' + #10 +
    '  float morphRaw = smoothstep(0.24, 0.76, p);' + #10 +
    '  float morphT = morphRaw * morphRaw * (3.0 - 2.0 * morphRaw);' + #10 +
    '  float morphBell = sin(morphT * 3.14159265);' + #10 +
    '  float colorRestore = smoothstep(0.70, 0.98, p);' + #10 +
    '' + #10 +
    '  // Campi di deformazione guidati dai gradienti reali dei due wallpaper' + #10 +
    '  vec2 gradA = sampleSketchGrad(u_texA, v_uv, u_res, u_texResA, 0.017) * 0.65 +' + #10 +
    '               sampleSketchGrad(u_texA, v_uv, u_res, u_texResA, 0.006) * 0.35;' + #10 +
    '  vec2 gradB = sampleSketchGrad(u_texB, v_uv, u_res, u_texResB, 0.017) * 0.65 +' + #10 +
    '               sampleSketchGrad(u_texB, v_uv, u_res, u_texResB, 0.006) * 0.35;' + #10 +
    '' + #10 +
    '  vec2 nCoord = vec2(v_uv.x * aspect, v_uv.y) * 2.8;' + #10 +
    '  vec2 organic = vec2(' + #10 +
    '    fbm(nCoord + vec2(4.2, u_time * 0.05)) - 0.5,' + #10 +
    '    fbm(nCoord + vec2(11.4, -u_time * 0.05)) - 0.5' + #10 +
    '  );' + #10 +
    '' + #10 +
    '  vec2 edgeFade = smoothstep(0.0, 0.08, v_uv) * smoothstep(0.0, 0.08, 1.0 - v_uv);' + #10 +
    '  float borderMask = edgeFade.x * edgeFade.y;' + #10 +
    '' + #10 +
    '  float lumA0 = sketchLum(colA0);' + #10 +
    '  float lumB0 = sketchLum(colB0);' + #10 +
    '  vec2 flowA = (gradB * 0.145 + vec2(lumB0 - lumA0, (lumA0 + lumB0) * 0.5 - 0.5) * 0.038 + organic * 0.04) * borderMask;' + #10 +
    '  vec2 flowB = (gradA * 0.145 + vec2(lumA0 - lumB0, (lumB0 + lumA0) * 0.5 - 0.5) * 0.038 - organic * 0.04) * borderMask;' + #10 +
    '' + #10 +
    '  vec2 centered = v_uv - 0.5;' + #10 +
    '  vec2 uvWarpedA = clamp(0.5 + centered * mix(1.0, 0.978, morphT * morphBell) + flowA * morphT, 0.001, 0.999);' + #10 +
    '  vec2 uvWarpedB = clamp(0.5 + centered * mix(1.0, 0.978, (1.0 - morphT) * morphBell) - flowB * (1.0 - morphT), 0.001, 0.999);' + #10 +
    '' + #10 +
    '  vec3 colA = texture(u_texA, coverUv(uvWarpedA, u_res, u_texResA)).rgb;' + #10 +
    '  vec3 colB = texture(u_texB, coverUv(uvWarpedB, u_res, u_texResB)).rgb;' + #10 +
    '' + #10 +
    '  // Estrazione dei contorni Sobel netti in 2 colori (bianco puro su nero profondo)' + #10 +
    '  float edgeMagA = sampleSobelEdge(u_texA, uvWarpedA, u_res, u_texResA);' + #10 +
    '  float edgeMagB = sampleSobelEdge(u_texB, uvWarpedB, u_res, u_texResB);' + #10 +
    '' + #10 +
    '  // Binarizzazione pulita a 2 colori (contorni bianchi netti + accenno silhouette alte luci)' + #10 +
    '  float contourA = smoothstep(0.14, 0.28, edgeMagA + smoothstep(0.76, 0.95, sketchLum(colA)) * 0.08);' + #10 +
    '  float contourB = smoothstep(0.14, 0.28, edgeMagB + smoothstep(0.76, 0.95, sketchLum(colB)) * 0.08);' + #10 +
    '' + #10 +
    '  // Morph tra i due campi di contorni mantenendo linee bianche/nere nette senza aloni grigi' + #10 +
    '  float rawMorphContour = mix(contourA, contourB, morphT);' + #10 +
    '  float crispContour = smoothstep(0.28, 0.52, rawMorphContour);' + #10 +
    '' + #10 +
    '  vec3 inkBlack = vec3(0.035, 0.038, 0.045);' + #10 +
    '  vec3 inkWhite = vec3(0.96, 0.965, 0.98);' + #10 +
    '  vec3 twoColorA = mix(inkBlack, inkWhite, smoothstep(0.32, 0.58, contourA));' + #10 +
    '  vec3 twoColorB = mix(inkBlack, inkWhite, smoothstep(0.32, 0.58, contourB));' + #10 +
    '  vec3 twoColorMorph = mix(inkBlack, inkWhite, crispContour);' + #10 +
    '' + #10 +
    '  // Fase 1: A drena il colore e si riduce ai soli contorni bianchi/neri' + #10 +
    '  float phase1Mask = smoothstep(0.0, 0.26, p);' + #10 +
    '  vec3 enterSketch = mix(colA, twoColorA, smoothstep(0.0, 1.0, clamp(sketchIn * 1.15 - (1.0 - contourA) * 0.14, 0.0, 1.0)));' + #10 +
    '' + #10 +
    '  // Fase 3: il colore di B rientra dai contorni verso i pieni fino al wallpaper completo' + #10 +
    '  float fillWave = clamp(colorRestore * 1.24 - (1.0 - contourB) * 0.18, 0.0, 1.0);' + #10 +
    '  fillWave = fillWave * fillWave * (3.0 - 2.0 * fillWave);' + #10 +
    '  vec3 exitSketch = mix(twoColorB, colB, fillWave);' + #10 +
    '' + #10 +
    '  // Raccordo pulito delle tre fasi' + #10 +
    '  float inMorphWindow = smoothstep(0.20, 0.30, p) * (1.0 - smoothstep(0.70, 0.80, p));' + #10 +
    '  vec3 baseMix = mix(enterSketch, exitSketch, smoothstep(0.45, 0.55, p));' + #10 +
    '  vec3 outCol = mix(baseMix, twoColorMorph, inMorphWindow);' + #10 +
    '' + #10 +
    '  // Garantisce inizio e fine esattamente fedeli ai due wallpaper originali' + #10 +
    '  outCol = mix(outCol, colA0, 1.0 - smoothstep(0.0, 0.015, p));' + #10 +
    '  outCol = mix(outCol, colB0, smoothstep(0.985, 1.0, p));' + #10 +
    '  // Silenzia eventuali warning su phase1Mask mantenendo transizione lineare' + #10 +
    '  outCol = mix(colA0, outCol, smoothstep(0.0, 0.02, phase1Mask + p));' + #10 +
    '' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

  EMBED_DEPTH_LAYERS_FRAG =
    '#version 330 core' + #10 +
    'in vec2 v_uv;' + #10 +
    'out vec4 fragColor;' + #10 +
    '' + #10 +
    'uniform sampler2D u_texA;' + #10 +
    'uniform sampler2D u_texB;' + #10 +
    'uniform float u_progress;' + #10 +
    'uniform float u_time;' + #10 +
    'uniform vec2 u_res;' + #10 +
    'uniform vec2 u_texResA;' + #10 +
    'uniform vec2 u_texResB;' + #10 +
    '' + #10 +
    'vec2 coverUv(vec2 uv, vec2 screenRes, vec2 texRes) {' + #10 +
    '  float sRatio = screenRes.x / max(screenRes.y, 1.0);' + #10 +
    '  float tRatio = texRes.x / max(texRes.y, 1.0);' + #10 +
    '  vec2 scale = vec2(1.0);' + #10 +
    '  if (sRatio > tRatio) {' + #10 +
    '    scale.y = tRatio / sRatio;' + #10 +
    '  } else {' + #10 +
    '    scale.x = sRatio / tRatio;' + #10 +
    '  }' + #10 +
    '  return (uv - 0.5) * scale + 0.5;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float hash21(vec2 p) {' + #10 +
    '  p = fract(p * vec2(123.34, 456.21));' + #10 +
    '  p += dot(p, p + 45.32);' + #10 +
    '  return fract(p.x * p.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float noise2D(vec2 p) {' + #10 +
    '  vec2 i = floor(p);' + #10 +
    '  vec2 f = fract(p);' + #10 +
    '  f = f * f * (3.0 - 2.0 * f);' + #10 +
    '  float a = hash21(i);' + #10 +
    '  float b = hash21(i + vec2(1.0, 0.0));' + #10 +
    '  float c = hash21(i + vec2(0.0, 1.0));' + #10 +
    '  float d = hash21(i + vec2(1.0, 1.0));' + #10 +
    '  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);' + #10 +
    '}' + #10 +
    '' + #10 +
    'float fbm(vec2 p) {' + #10 +
    '  float v = 0.0;' + #10 +
    '  float amp = 0.5;' + #10 +
    '  mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    v += amp * noise2D(p);' + #10 +
    '    p = rot * p * 2.04 + vec2(13.1, 7.7);' + #10 +
    '    amp *= 0.5;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    '' + #10 +
    'float dlLum(vec3 c) {' + #10 +
    '  return dot(c, vec3(0.2126, 0.7152, 0.0722));' + #10 +
    '}' + #10 +
    '' + #10 +
    'float dlSat(vec3 c) {' + #10 +
    '  float mx = max(c.r, max(c.g, c.b));' + #10 +
    '  float mn = min(c.r, min(c.g, c.b));' + #10 +
    '  return (mx - mn) / (mx + 0.001);' + #10 +
    '}' + #10 +
    '' + #10 +
    '// Restituisce vec4(rgb, depth01) con stima euristica multi-indizio + filtro edge-aware' + #10 +
    'vec4 evalDepthLayerSample(vec2 uv) {' + #10 +
    '  vec2 clampedUv = clamp(uv, 0.001, 0.999);' + #10 +
    '  vec3 c0 = texture(u_texB, coverUv(clampedUv, u_res, u_texResB)).rgb;' + #10 +
    '' + #10 +
    '  float aspect = u_res.x / max(u_res.y, 1.0);' + #10 +
    '  vec2 r1 = vec2(0.0065 / max(aspect * 0.56, 0.5), 0.0065);' + #10 +
    '  vec2 r2 = r1 * 2.4;' + #10 +
    '' + #10 +
    '  vec3 cL  = texture(u_texB, coverUv(clamp(clampedUv + vec2(-r1.x,  0.0 ), 0.001, 0.999), u_res, u_texResB)).rgb;' + #10 +
    '  vec3 cR  = texture(u_texB, coverUv(clamp(clampedUv + vec2( r1.x,  0.0 ), 0.001, 0.999), u_res, u_texResB)).rgb;' + #10 +
    '  vec3 cU  = texture(u_texB, coverUv(clamp(clampedUv + vec2( 0.0,  -r1.y), 0.001, 0.999), u_res, u_texResB)).rgb;' + #10 +
    '  vec3 cD  = texture(u_texB, coverUv(clamp(clampedUv + vec2( 0.0,   r1.y), 0.001, 0.999), u_res, u_texResB)).rgb;' + #10 +
    '' + #10 +
    '  vec3 cNW = texture(u_texB, coverUv(clamp(clampedUv + vec2(-r2.x, -r2.y), 0.001, 0.999), u_res, u_texResB)).rgb;' + #10 +
    '  vec3 cNE = texture(u_texB, coverUv(clamp(clampedUv + vec2( r2.x, -r2.y), 0.001, 0.999), u_res, u_texResB)).rgb;' + #10 +
    '  vec3 cSW = texture(u_texB, coverUv(clamp(clampedUv + vec2(-r2.x,  r2.y), 0.001, 0.999), u_res, u_texResB)).rgb;' + #10 +
    '  vec3 cSE = texture(u_texB, coverUv(clamp(clampedUv + vec2( r2.x,  r2.y), 0.001, 0.999), u_res, u_texResB)).rgb;' + #10 +
    '' + #10 +
    '  // Media bilaterale guidata dal colore: mantiene coerente la profondità dentro lo stesso oggetto e netta sui contorni' + #10 +
    '  float wL  = exp(-dot(cL  - c0, cL  - c0) * 16.0);' + #10 +
    '  float wR  = exp(-dot(cR  - c0, cR  - c0) * 16.0);' + #10 +
    '  float wU  = exp(-dot(cU  - c0, cU  - c0) * 16.0);' + #10 +
    '  float wD  = exp(-dot(cD  - c0, cD  - c0) * 16.0);' + #10 +
    '  float wNW = exp(-dot(cNW - c0, cNW - c0) * 14.0) * 0.7;' + #10 +
    '  float wNE = exp(-dot(cNE - c0, cNE - c0) * 14.0) * 0.7;' + #10 +
    '  float wSW = exp(-dot(cSW - c0, cSW - c0) * 14.0) * 0.7;' + #10 +
    '  float wSE = exp(-dot(cSE - c0, cSE - c0) * 14.0) * 0.7;' + #10 +
    '' + #10 +
    '  float wSum = 1.0 + wL + wR + wU + wD + wNW + wNE + wSW + wSE;' + #10 +
    '  vec3 cSmooth = (c0 + cL * wL + cR * wR + cU * wU + cD * wD +' + #10 +
    '                  cNW * wNW + cNE * wNE + cSW * wSW + cSE * wSE) / wSum;' + #10 +
    '' + #10 +
    '  // Indizio 1: Nitidezza / fuoco locale (bokeh morbido = sfondo, dettagli nitidi = soggetto/primo piano)' + #10 +
    '  float hf = (length(c0 - cL) + length(c0 - cR) + length(c0 - cU) + length(c0 - cD)) * 0.25;' + #10 +
    '  float mf = (length(c0 - cNW) + length(c0 - cNE) + length(c0 - cSW) + length(c0 - cSE)) * 0.25;' + #10 +
    '  float focusCue = smoothstep(0.025, 0.30, hf * 0.65 + mf * 0.35);' + #10 +
    '' + #10 +
    '  // Indizio 2: Prospettiva verticale (in alto sfondo/cielo, in basso terreno/primo piano)' + #10 +
    '  float yCue = smoothstep(0.04, 0.96, clampedUv.y);' + #10 +
    '' + #10 +
    '  // Indizio 3: Prospettiva atmosferica (piani lontani meno saturi e più chiari/velati)' + #10 +
    '  float lum = dlLum(cSmooth);' + #10 +
    '  float sat = dlSat(cSmooth);' + #10 +
    '  float chromaCue = smoothstep(0.05, 0.65, sat);' + #10 +
    '' + #10 +
    '  // Indizio 4: Silhouette scure in basso/centro e spinta indietro per cieli chiari e uniformi in alto' + #10 +
    '  float darkFgCue = (1.0 - smoothstep(0.20, 0.80, lum)) * smoothstep(0.18, 0.85, clampedUv.y);' + #10 +
    '  float skyPush = smoothstep(0.45, 0.92, lum) * (1.0 - smoothstep(0.0, 0.58, clampedUv.y)) * (1.0 - focusCue * 0.75);' + #10 +
    '' + #10 +
    '  // Indizio 5: Salienza centrale per soggetti a fuoco che si estendono nella metà superiore' + #10 +
    '  vec2 fromCenter = (clampedUv - vec2(0.5, 0.54)) * vec2(1.05, 0.95);' + #10 +
    '  float centerSalience = (1.0 - smoothstep(0.16, 0.62, length(fromCenter))) * focusCue;' + #10 +
    '' + #10 +
    '  float rawDepth = yCue * 0.45 + focusCue * 0.25 + chromaCue * 0.15 +' + #10 +
    '                   darkFgCue * 0.14 + centerSalience * 0.15 - skyPush * 0.24;' + #10 +
    '' + #10 +
    '  // Normalizzazione morbida per sfruttare tutti e 5 i livelli di profondità' + #10 +
    '  float depth01 = clamp((rawDepth - 0.08) / 0.84, 0.0, 1.0);' + #10 +
    '  return vec4(c0, depth01);' + #10 +
    '}' + #10 +
    '' + #10 +
    'void main() {' + #10 +
    '  float p = clamp(u_progress, 0.0, 1.0);' + #10 +
    '' + #10 +
    '  vec3 colA0 = texture(u_texA, coverUv(v_uv, u_res, u_texResA)).rgb;' + #10 +
    '  vec4 baseB = evalDepthLayerSample(v_uv);' + #10 +
    '  vec3 colB0 = baseB.rgb;' + #10 +
    '  float baseDepth = baseB.a;' + #10 +
    '' + #10 +
    '  if (p <= 0.001) {' + #10 +
    '    fragColor = vec4(colA0, 1.0);' + #10 +
    '    return;' + #10 +
    '  }' + #10 +
    '  if (p >= 0.999) {' + #10 +
    '    fragColor = vec4(colB0, 1.0);' + #10 +
    '    return;' + #10 +
    '  }' + #10 +
    '' + #10 +
    '  // Fase iniziale: rapida dissolvenza dell''immagine precedente verso lo sfondo nero' + #10 +
    '  float fadeToBlack = smoothstep(0.0, 0.16, p);' + #10 +
    '  vec3 canvas = mix(colA0, vec3(0.0), fadeToBlack);' + #10 +
    '  float bandEps = 0.024;' + #10 +
    '' + #10 +
    '  // 5 piani di profondità applicati in sequenza sullo sfondo nero dal più lontano (0) al più vicino (4)' + #10 +
    '  for (int i = 0; i < 5; i++) {' + #10 +
    '    float fi = float(i);' + #10 +
    '    float startT = 0.12 + fi * 0.145;' + #10 +
    '    float endT = startT + 0.28;' + #10 +
    '    float lt = clamp((p - startT) / (endT - startT), 0.0, 1.0);' + #10 +
    '    if (lt <= 0.0005) {' + #10 +
    '      continue;' + #10 +
    '    }' + #10 +
    '' + #10 +
    '    // Easing fluido con atterraggio morbido sul piano finale' + #10 +
    '    float eased = 1.0 - pow(1.0 - lt, 3.0);' + #10 +
    '    float motionBell = sin(eased * 3.14159265);' + #10 +
    '' + #10 +
    '    // Soglie della fascia di profondità per questo layer' + #10 +
    '    float lowD = fi * 0.20;' + #10 +
    '    float highD = (fi + 1.0) * 0.20;' + #10 +
    '' + #10 +
    '    // Leggero parallasse e rientro in profondità Z mentre il layer si posa' + #10 +
    '    vec2 uvL = v_uv;' + #10 +
    '    vec3 layerCol = colB0;' + #10 +
    '    float dL = baseDepth;' + #10 +
    '' + #10 +
    '    if (lt < 0.999) {' + #10 +
    '      float zScale = mix(1.0 + 0.022 + fi * 0.011, 1.0, eased);' + #10 +
    '      float ySlide = (1.0 - eased) * (0.010 + fi * 0.006);' + #10 +
    '      uvL = (v_uv - vec2(0.5, 0.5)) / zScale + vec2(0.5, 0.5 + ySlide);' + #10 +
    '      vec4 sampL = evalDepthLayerSample(uvL);' + #10 +
    '      layerCol = sampL.rgb;' + #10 +
    '      dL = sampL.a;' + #10 +
    '    }' + #10 +
    '' + #10 +
    '    float inBounds = step(0.0, uvL.x) * step(uvL.x, 1.0) * step(0.0, uvL.y) * step(uvL.y, 1.0);' + #10 +
    '' + #10 +
    '    // Scontorno del solo livello corrente (esclude i pixel appartenenti ad altri piani)' + #10 +
    '    float lowMask = (i == 0) ? 1.0 : smoothstep(lowD - bandEps, lowD + bandEps, dL);' + #10 +
    '    float highMask = (i == 4) ? 1.0 : (1.0 - smoothstep(highD - bandEps, highD + bandEps, dL));' + #10 +
    '    float cutoutMask = lowMask * highMask * inBounds;' + #10 +
    '' + #10 +
    '    // Ombra morbida di stacco proiettata dal layer sui piani sottostanti durante l''ingresso' + #10 +
    '    if (i > 0 && motionBell > 0.01) {' + #10 +
    '      vec2 shOffset = vec2(0.0045, 0.0085) * (0.8 + fi * 0.25) * (0.4 + 0.6 * motionBell);' + #10 +
    '      vec2 shUv = clamp(uvL - shOffset, 0.001, 0.999);' + #10 +
    '      float dSh = evalDepthLayerSample(shUv).a;' + #10 +
    '      float shLow = smoothstep(lowD - bandEps, lowD + bandEps, dSh);' + #10 +
    '      float shHigh = (i == 4) ? 1.0 : (1.0 - smoothstep(highD - bandEps, highD + bandEps, dSh));' + #10 +
    '      float castShadow = shLow * shHigh * (1.0 - cutoutMask) * motionBell * (0.30 + fi * 0.04);' + #10 +
    '      canvas *= (1.0 - clamp(castShadow, 0.0, 0.45));' + #10 +
    '    }' + #10 +
    '' + #10 +
    '    // Leggero profilo luminoso lungo il bordo dello scontorno mentre il piano si appoggia' + #10 +
    '    float contourRim = (1.0 - abs(lowMask * 2.0 - 1.0)) * highMask * inBounds * motionBell;' + #10 +
    '    vec3 litLayer = layerCol + vec3(0.10, 0.11, 0.13) * contourRim * (0.35 + fi * 0.12);' + #10 +
    '' + #10 +
    '    float layerAlpha = cutoutMask * smoothstep(0.0, 0.72, eased);' + #10 +
    '    canvas = mix(canvas, litLayer, layerAlpha);' + #10 +
    '  }' + #10 +
    '' + #10 +
    '  // Raccordo finale pulito verso il wallpaper completo senza cuciture residue' + #10 +
    '  float finalLock = smoothstep(0.94, 1.0, p);' + #10 +
    '  vec3 outCol = mix(canvas, colB0, finalLock);' + #10 +
    '  outCol = mix(colA0, outCol, smoothstep(0.0, 0.012, p));' + #10 +
    '  fragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);' + #10 +
    '}' + #10 +
    '';

type
  TShaderEntry = record
    Name: string;
    ProgramId: GLuint;
    FallbackLogged: Boolean;
  end;

  TShaderOutputSlot = record
    TexA, TexB: GLuint;
    {$IFDEF DARWIN}
    VAO: GLuint;
    {$ENDIF}
    TexW_A, TexH_A, TexW_B, TexH_B: Single;
    HasTexA, HasTexB: Boolean;
  end;

var
  GShaders: array of TShaderEntry;
  GTexSlots: array of TShaderOutputSlot;
  GActiveShaderIdx: Integer = 0;
  GFadeShaderIdx: Integer = 0;
  GInitialized: Boolean = False;
  GVAO, GVBO: GLuint;
  GScreenW, GScreenH: Single;
  GShaderLogLock: TCriticalSection = nil;
  GShaderLogs: TStringList = nil;

procedure AppendShaderLog(const Msg: string);
var
  Clean: string;
begin
  Clean := Trim(Msg);
  if Clean = '' then Exit;
  {$IFDEF UNIX}
  try
    WriteLn(StdErr, '[WallCycle GL] ', Clean);
  except
  end;
  {$ENDIF}
  if (GShaderLogLock <> nil) and (GShaderLogs <> nil) then
  begin
    GShaderLogLock.Enter;
    try
      if GShaderLogs.Count >= 200 then
        GShaderLogs.Delete(0);
      GShaderLogs.Add(Clean);
    finally
      GShaderLogLock.Leave;
    end;
  end;
end;

procedure DrainShaderEngineLogs(Target: TStrings);
var
  I: Integer;
begin
  if (Target = nil) or (GShaderLogLock = nil) or (GShaderLogs = nil) then Exit;
  GShaderLogLock.Enter;
  try
    for I := 0 to GShaderLogs.Count - 1 do
      Target.Add(GShaderLogs[I]);
    GShaderLogs.Clear;
  finally
    GShaderLogLock.Leave;
  end;
end;

procedure EnsureOutputSlot(AOutIdx: Integer);
var
  OldLen, I: Integer;
begin
  if (not GInitialized) or (AOutIdx < 0) then Exit;
  if AOutIdx < Length(GTexSlots) then Exit;
  OldLen := Length(GTexSlots);
  SetLength(GTexSlots, AOutIdx + 1);
  for I := OldLen to AOutIdx do
  begin
    GTexSlots[I].TexA := 0;
    GTexSlots[I].TexB := 0;
    {$IFDEF DARWIN}
    GTexSlots[I].VAO := 0;
    {$ENDIF}
    glGenTextures(1, @GTexSlots[I].TexA);
    glGenTextures(1, @GTexSlots[I].TexB);
    GTexSlots[I].TexW_A := GScreenW;
    GTexSlots[I].TexH_A := GScreenH;
    GTexSlots[I].TexW_B := GScreenW;
    GTexSlots[I].TexH_B := GScreenH;
    GTexSlots[I].HasTexA := False;
    GTexSlots[I].HasTexB := False;
  end;
end;

function LoadOptionalOverride(const APath, AFallback: string): string;
var
  SL: TStringList;
begin
  if (APath <> '') and FileExists(APath) then
  begin
    SL := TStringList.Create;
    try
      try
        SL.LoadFromFile(APath);
        Result := SL.Text;
        Exit;
      except
        on E: Exception do
          AppendShaderLog(Format('GLSL override read error [%s]: %s — using embedded shader.', [APath, E.Message]));
      end;
    finally
      SL.Free;
    end;
  end;
  Result := AFallback;
end;

function NormalizeGlInfoLog(const Raw: string): string;
var
  S: string;
begin
  S := StringReplace(Raw, #13#10, ' | ', [rfReplaceAll]);
  S := StringReplace(S, #10, ' | ', [rfReplaceAll]);
  S := StringReplace(S, #13, ' | ', [rfReplaceAll]);
  S := Trim(S);
  if Length(S) > 600 then
    S := Copy(S, 1, 600) + '...';
  if S = '' then
    S := '(no driver info log)';
  Result := S;
end;

function ReadShaderInfoLog(AShader: GLuint): string;
var
  LogLen: GLint;
  Written: GLsizei;
  Buf: AnsiString;
begin
  Result := '';
  if (AShader = 0) or (not Assigned(glGetShaderiv)) or (not Assigned(glGetShaderInfoLog)) then Exit;
  LogLen := 0;
  glGetShaderiv(AShader, GL_INFO_LOG_LENGTH, @LogLen);
  if LogLen <= 1 then Exit;
  if LogLen > 8192 then LogLen := 8192;
  SetLength(Buf, LogLen);
  FillChar(Buf[1], LogLen, 0);
  Written := 0;
  glGetShaderInfoLog(AShader, LogLen, @Written, PGLchar(@Buf[1]));
  if Written > 0 then
  begin
    if Written > Length(Buf) then Written := Length(Buf);
    Result := Copy(Buf, 1, Written);
  end
  else
    Result := StrPas(PChar(@Buf[1]));
end;

function ReadProgramInfoLog(AProgram: GLuint): string;
var
  LogLen: GLint;
  Written: GLsizei;
  Buf: AnsiString;
begin
  Result := '';
  if (AProgram = 0) or (not Assigned(glGetProgramiv)) or (not Assigned(glGetProgramInfoLog)) then Exit;
  LogLen := 0;
  glGetProgramiv(AProgram, GL_INFO_LOG_LENGTH, @LogLen);
  if LogLen <= 1 then Exit;
  if LogLen > 8192 then LogLen := 8192;
  SetLength(Buf, LogLen);
  FillChar(Buf[1], LogLen, 0);
  Written := 0;
  glGetProgramInfoLog(AProgram, LogLen, @Written, PGLchar(@Buf[1]));
  if Written > 0 then
  begin
    if Written > Length(Buf) then Written := Length(Buf);
    Result := Copy(Buf, 1, Written);
  end
  else
    Result := StrPas(PChar(@Buf[1]));
end;

function CompileStage(const AShaderName: string; AType: GLenum; const ASrc: string): GLuint;
var
  P: PChar;
  Ok: GLint;
  StageLabel, InfoLog: string;
begin
  Result := glCreateShader(AType);
  if Result = 0 then
  begin
    AppendShaderLog(Format('GLSL "%s": glCreateShader failed.', [AShaderName]));
    Exit;
  end;
  P := PChar(ASrc);
  glShaderSource(Result, 1, @P, nil);
  glCompileShader(Result);
  Ok := 0;
  glGetShaderiv(Result, GL_COMPILE_STATUS, @Ok);
  if Ok = 0 then
  begin
    if AType = GL_VERTEX_SHADER then
      StageLabel := 'vertex'
    else if AType = GL_FRAGMENT_SHADER then
      StageLabel := 'fragment'
    else
      StageLabel := 'stage-' + IntToStr(Ord(AType));
    InfoLog := NormalizeGlInfoLog(ReadShaderInfoLog(Result));
    AppendShaderLog(Format('GLSL compile error [%s / %s]: %s', [AShaderName, StageLabel, InfoLog]));
    glDeleteShader(Result);
    Result := 0;
  end;
end;

function LinkProgramFromSource(const AShaderName, AVertSrc, AFragSrc: string): GLuint;
var
  VS, FS: GLuint;
  LinkOk: GLint;
  InfoLog: string;
begin
  Result := 0;
  VS := CompileStage(AShaderName, GL_VERTEX_SHADER, AVertSrc);
  FS := CompileStage(AShaderName, GL_FRAGMENT_SHADER, AFragSrc);
  if (VS = 0) or (FS = 0) then
  begin
    if VS <> 0 then glDeleteShader(VS);
    if FS <> 0 then glDeleteShader(FS);
    Exit;
  end;

  Result := glCreateProgram();
  if Result = 0 then
  begin
    AppendShaderLog(Format('GLSL "%s": glCreateProgram failed.', [AShaderName]));
    glDeleteShader(VS);
    glDeleteShader(FS);
    Exit;
  end;

  glAttachShader(Result, VS);
  glAttachShader(Result, FS);
  glLinkProgram(Result);
  glDeleteShader(VS);
  glDeleteShader(FS);

  if Assigned(glGetProgramiv) then
  begin
    LinkOk := 0;
    glGetProgramiv(Result, GL_LINK_STATUS, @LinkOk);
    if LinkOk = 0 then
    begin
      InfoLog := NormalizeGlInfoLog(ReadProgramInfoLog(Result));
      AppendShaderLog(Format('GLSL link error [%s]: %s', [AShaderName, InfoLog]));
      glDeleteProgram(Result);
      Result := 0;
    end;
  end;
end;

procedure UploadBytesToTexture(const ATex: TShaderTextureData; ATexId: GLuint;
  out OW, OH: Single; out AHasTex: Boolean);
begin
  if (ATex.Width <= 0) or (ATex.Height <= 0) or (Length(ATex.RGB) < ATex.Width * ATex.Height * 3) then
    Exit;

  OW := ATex.Width;
  OH := ATex.Height;
  glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
  glBindTexture(GL_TEXTURE_2D, ATexId);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
  glTexImage2D(GL_TEXTURE_2D, 0, GL_RGB8, ATex.Width, ATex.Height, 0,
    GL_RGB, GL_UNSIGNED_BYTE, @ATex.RGB[0]);
  AHasTex := True;
end;

procedure InitShaderEngine(AWidth, AHeight: Integer; const AShaderDir: string);
const
  Quad: array[0..7] of Single = (-1, -1,  1, -1,  -1, 1,  1, 1);
  Names: array[0..23] of string = (
    'fade', 'wipe', 'left', 'right', 'center',
    'film_burn', 'natural_wave', 'rain_melt', 'ink_dissolve', 'prism_wipe',
    'earthquake_collapse', 'puzzle_build', 'kaleido_prism', 'bioluminescent_spores',
    'shattered_glass', 'temporal_vortex', 'dune_drift', 'atelier_louvers',
    'flip_tiles', 'mosaic_overlay', 'fluid_morph', 'mono_morph', 'sketch_morph',
    'depth_layers'
  );
var
  I, FailedCount: Integer;
  VertSrc, FragSrc, BaseDir, VertOverride, FragOverride, FailedList: string;
  Fallbacks: array[0..23] of string;
begin
  if GInitialized then
    ShutdownShaderEngine;
  GScreenW := Max(1, AWidth);
  GScreenH := Max(1, AHeight);
  SetLength(GTexSlots, 0);

  Fallbacks[0] := EMBED_FADE_FRAG;
  Fallbacks[1] := EMBED_WIPE_FRAG;
  Fallbacks[2] := EMBED_LEFT_FRAG;
  Fallbacks[3] := EMBED_RIGHT_FRAG;
  Fallbacks[4] := EMBED_CENTER_FRAG;
  Fallbacks[5] := EMBED_FILM_BURN_FRAG;
  Fallbacks[6] := EMBED_NATURAL_WAVE_FRAG;
  Fallbacks[7] := EMBED_RAIN_MELT_FRAG;
  Fallbacks[8] := EMBED_INK_DISSOLVE_FRAG;
  Fallbacks[9] := EMBED_PRISM_WIPE_FRAG;
  Fallbacks[10] := EMBED_EARTHQUAKE_COLLAPSE_FRAG;
  Fallbacks[11] := EMBED_PUZZLE_BUILD_FRAG;
  Fallbacks[12] := EMBED_KALEIDO_PRISM_FRAG;
  Fallbacks[13] := EMBED_BIOLUMINESCENT_SPORES_FRAG;
  Fallbacks[14] := EMBED_SHATTERED_GLASS_FRAG;
  Fallbacks[15] := EMBED_TEMPORAL_VORTEX_FRAG;
  Fallbacks[16] := EMBED_DUNE_DRIFT_FRAG;
  Fallbacks[17] := EMBED_ATELIER_LOUVERS_FRAG;
  Fallbacks[18] := EMBED_FLIP_TILES_FRAG;
  Fallbacks[19] := EMBED_MOSAIC_OVERLAY_FRAG;
  Fallbacks[20] := EMBED_FLUID_MORPH_FRAG;
  Fallbacks[21] := EMBED_MONO_MORPH_FRAG;
  Fallbacks[22] := EMBED_SKETCH_MORPH_FRAG;
  Fallbacks[23] := EMBED_DEPTH_LAYERS_FRAG;

  glGenVertexArrays(1, @GVAO);
  glGenBuffers(1, @GVBO);
  glBindVertexArray(GVAO);
  glBindBuffer(GL_ARRAY_BUFFER, GVBO);
  glBufferData(GL_ARRAY_BUFFER, SizeOf(Quad), @Quad[0], GL_STATIC_DRAW);
  glEnableVertexAttribArray(0);
  glVertexAttribPointer(0, 2, GL_FLOAT, GLboolean(GL_FALSE), 2 * SizeOf(Single), nil);

  BaseDir := '';
  if AShaderDir <> '' then
    BaseDir := IncludeTrailingPathDelimiter(AShaderDir);

  if BaseDir <> '' then
    VertOverride := BaseDir + 'fullscreen.vert'
  else
    VertOverride := '';
  VertSrc := LoadOptionalOverride(VertOverride, EMBED_VERT_SRC);

  FailedCount := 0;
  FailedList := '';
  SetLength(GShaders, Length(Names));
  for I := 0 to High(Names) do
  begin
    GShaders[I].Name := Names[I];
    GShaders[I].FallbackLogged := False;
    if BaseDir <> '' then
      FragOverride := BaseDir + Names[I] + '.frag'
    else
      FragOverride := '';
    FragSrc := LoadOptionalOverride(FragOverride, Fallbacks[I]);
    GShaders[I].ProgramId := LinkProgramFromSource(Names[I], VertSrc, FragSrc);
    if (GShaders[I].ProgramId = 0) and ((VertSrc <> EMBED_VERT_SRC) or (FragSrc <> Fallbacks[I])) then
    begin
      AppendShaderLog(Format('GLSL override fallback [%s]: retrying with embedded shader.', [Names[I]]));
      GShaders[I].ProgramId := LinkProgramFromSource(Names[I], EMBED_VERT_SRC, Fallbacks[I]);
    end;
    if GShaders[I].ProgramId = 0 then
    begin
      Inc(FailedCount);
      if FailedList <> '' then FailedList := FailedList + ', ';
      FailedList := FailedList + Names[I];
    end;
  end;

  if FailedCount > 0 then
  begin
    if GShaders[0].ProgramId = 0 then
      AppendShaderLog(Format('GLSL critical: %d/%d shaders failed including fallback "fade" (%s).',
        [FailedCount, Length(Names), FailedList]))
    else
      AppendShaderLog(Format('GLSL warning: %d/%d transition shaders failed (%s) — affected effects will fall back to "fade".',
        [FailedCount, Length(Names), FailedList]));
  end;

  GFadeShaderIdx := 0;
  GActiveShaderIdx := 0;
  GInitialized := True;
  EnsureOutputSlot(0);
end;

procedure UpdateShaderViewport(AWidth, AHeight: Integer);
begin
  GScreenW := Max(1, AWidth);
  GScreenH := Max(1, AHeight);
  if GInitialized then
    glViewport(0, 0, Round(GScreenW), Round(GScreenH));
end;

procedure SelectActiveShader(const AName: string);
var
  I: Integer;
begin
  for I := 0 to High(GShaders) do
    if GShaders[I].Name = AName then
    begin
      if GShaders[I].ProgramId <> 0 then
        GActiveShaderIdx := I
      else
      begin
        GActiveShaderIdx := GFadeShaderIdx;
        if not GShaders[I].FallbackLogged then
        begin
          GShaders[I].FallbackLogged := True;
          AppendShaderLog(Format('GLSL fallback: shader "%s" failed to compile/link — using "fade" instead.', [AName]));
        end;
      end;
      Exit;
    end;
  GActiveShaderIdx := GFadeShaderIdx;
end;

procedure UploadTextureDataAForOutput(AOutIdx: Integer; const ATex: TShaderTextureData);
begin
  if (not GInitialized) or (AOutIdx < 0) then Exit;
  EnsureOutputSlot(AOutIdx);
  if GTexSlots[AOutIdx].TexA = 0 then
    glGenTextures(1, @GTexSlots[AOutIdx].TexA);
  UploadBytesToTexture(ATex, GTexSlots[AOutIdx].TexA,
    GTexSlots[AOutIdx].TexW_A, GTexSlots[AOutIdx].TexH_A, GTexSlots[AOutIdx].HasTexA);
end;

procedure UploadTextureDataBForOutput(AOutIdx: Integer; const ATex: TShaderTextureData);
begin
  if (not GInitialized) or (AOutIdx < 0) then Exit;
  EnsureOutputSlot(AOutIdx);
  if GTexSlots[AOutIdx].TexB = 0 then
    glGenTextures(1, @GTexSlots[AOutIdx].TexB);
  UploadBytesToTexture(ATex, GTexSlots[AOutIdx].TexB,
    GTexSlots[AOutIdx].TexW_B, GTexSlots[AOutIdx].TexH_B, GTexSlots[AOutIdx].HasTexB);
  if not GTexSlots[AOutIdx].HasTexA then
  begin
    if GTexSlots[AOutIdx].TexA = 0 then
      glGenTextures(1, @GTexSlots[AOutIdx].TexA);
    UploadBytesToTexture(ATex, GTexSlots[AOutIdx].TexA,
      GTexSlots[AOutIdx].TexW_A, GTexSlots[AOutIdx].TexH_A, GTexSlots[AOutIdx].HasTexA);
  end;
end;

procedure PromoteTextureBToAForOutput(AOutIdx: Integer);
var
  TmpId: GLuint;
  TmpW, TmpH: Single;
begin
  if (not GInitialized) or (AOutIdx < 0) or (AOutIdx >= Length(GTexSlots)) then Exit;
  if not GTexSlots[AOutIdx].HasTexB then Exit;

  TmpId := GTexSlots[AOutIdx].TexA;
  GTexSlots[AOutIdx].TexA := GTexSlots[AOutIdx].TexB;
  GTexSlots[AOutIdx].TexB := TmpId;

  TmpW := GTexSlots[AOutIdx].TexW_A;
  GTexSlots[AOutIdx].TexW_A := GTexSlots[AOutIdx].TexW_B;
  GTexSlots[AOutIdx].TexW_B := TmpW;

  TmpH := GTexSlots[AOutIdx].TexH_A;
  GTexSlots[AOutIdx].TexH_A := GTexSlots[AOutIdx].TexH_B;
  GTexSlots[AOutIdx].TexH_B := TmpH;

  GTexSlots[AOutIdx].HasTexA := True;
end;

procedure PromoteAllTexturesBToA;
var
  I: Integer;
begin
  for I := 0 to High(GTexSlots) do
    PromoteTextureBToAForOutput(I);
end;

procedure ReleaseUnusedTransitionTextures;
var
  I: Integer;
  ReleasedAny: Boolean;
begin
  if not GInitialized then Exit;
  ReleasedAny := False;
  for I := 0 to High(GTexSlots) do
  begin
    if GTexSlots[I].TexB <> 0 then
    begin
      glDeleteTextures(1, @GTexSlots[I].TexB);
      GTexSlots[I].TexB := 0;
      GTexSlots[I].TexW_B := GScreenW;
      GTexSlots[I].TexH_B := GScreenH;
      GTexSlots[I].HasTexB := False;
      ReleasedAny := True;
    end;
  end;
  if ReleasedAny then
    glFlush;
end;

function HasTextureAForOutput(AOutIdx: Integer): Boolean;
begin
  Result := GInitialized and (AOutIdx >= 0) and (AOutIdx < Length(GTexSlots)) and
            GTexSlots[AOutIdx].HasTexA;
end;

procedure DrawWithProgramForOutput(AOutIdx: Integer; Prog: GLuint; AProgress, ATimeSec: Single);
var
  SlotIdx: Integer;
  TexBId: GLuint;
  TexBW, TexBH: Single;
begin
  if (not GInitialized) or (Prog = 0) or (Length(GTexSlots) = 0) then Exit;
  SlotIdx := AOutIdx;
  if (SlotIdx < 0) or (SlotIdx >= Length(GTexSlots)) or (not GTexSlots[SlotIdx].HasTexA) then
    SlotIdx := 0;
  if not GTexSlots[SlotIdx].HasTexA then Exit;

  if GTexSlots[SlotIdx].HasTexB and (GTexSlots[SlotIdx].TexB <> 0) then
  begin
    TexBId := GTexSlots[SlotIdx].TexB;
    TexBW := GTexSlots[SlotIdx].TexW_B;
    TexBH := GTexSlots[SlotIdx].TexH_B;
  end
  else
  begin
    TexBId := GTexSlots[SlotIdx].TexA;
    TexBW := GTexSlots[SlotIdx].TexW_A;
    TexBH := GTexSlots[SlotIdx].TexH_A;
  end;

  glUseProgram(Prog);

  glActiveTexture(GL_TEXTURE0);
  glBindTexture(GL_TEXTURE_2D, GTexSlots[SlotIdx].TexA);
  glUniform1i(glGetUniformLocation(Prog, 'u_texA'), 0);

  glActiveTexture(GL_TEXTURE1);
  glBindTexture(GL_TEXTURE_2D, TexBId);
  glUniform1i(glGetUniformLocation(Prog, 'u_texB'), 1);

  glUniform1f(glGetUniformLocation(Prog, 'u_progress'), AProgress);
  glUniform1f(glGetUniformLocation(Prog, 'u_time'), ATimeSec);
  glUniform2f(glGetUniformLocation(Prog, 'u_res'), GScreenW, GScreenH);
  glUniform2f(glGetUniformLocation(Prog, 'u_texResA'), GTexSlots[SlotIdx].TexW_A, GTexSlots[SlotIdx].TexH_A);
  glUniform2f(glGetUniformLocation(Prog, 'u_texResB'), TexBW, TexBH);

  {$IFDEF DARWIN}
  // OpenGL Core Profile VAOs are per-context (not shared across shareContext);
  // lazily create a local VAO bound to the shared GVBO on secondary displays.
  if AOutIdx > 0 then
  begin
    EnsureOutputSlot(AOutIdx);
    if GTexSlots[AOutIdx].VAO = 0 then
    begin
      glGenVertexArrays(1, @GTexSlots[AOutIdx].VAO);
      glBindVertexArray(GTexSlots[AOutIdx].VAO);
      glBindBuffer(GL_ARRAY_BUFFER, GVBO);
      glEnableVertexAttribArray(0);
      glVertexAttribPointer(0, 2, GL_FLOAT, GLboolean(GL_FALSE), 2 * SizeOf(Single), nil);
    end
    else
      glBindVertexArray(GTexSlots[AOutIdx].VAO);
  end
  else
    glBindVertexArray(GVAO);
  {$ELSE}
  glBindVertexArray(GVAO);
  {$ENDIF}
  glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
end;

procedure RenderStaticWallpaperForOutput(AOutIdx: Integer);
begin
  if (not GInitialized) or (Length(GShaders) = 0) then Exit;
  DrawWithProgramForOutput(AOutIdx, GShaders[GFadeShaderIdx].ProgramId, 0.0, 0.0);
end;

procedure RenderWallpaperFrameForOutput(AOutIdx: Integer; AProgress, ATimeSec: Single);
var
  Prog: GLuint;
begin
  if (not GInitialized) or (Length(GShaders) = 0) then Exit;
  Prog := GShaders[GActiveShaderIdx].ProgramId;
  if Prog = 0 then
    Prog := GShaders[GFadeShaderIdx].ProgramId;
  DrawWithProgramForOutput(AOutIdx, Prog, AProgress, ATimeSec);
end;

procedure UploadTextureDataA(const ATex: TShaderTextureData);
begin
  UploadTextureDataAForOutput(0, ATex);
end;

procedure UploadTextureDataB(const ATex: TShaderTextureData);
begin
  UploadTextureDataBForOutput(0, ATex);
end;

procedure PromoteTextureBToA;
begin
  PromoteTextureBToAForOutput(0);
end;

function HasTextureA: Boolean;
begin
  Result := HasTextureAForOutput(0);
end;

procedure RenderStaticWallpaper;
begin
  RenderStaticWallpaperForOutput(0);
end;

procedure RenderWallpaperFrame(AProgress, ATimeSec: Single);
begin
  RenderWallpaperFrameForOutput(0, AProgress, ATimeSec);
end;

procedure ShutdownShaderEngine;
var
  I: Integer;
begin
  if not GInitialized then Exit;
  for I := 0 to High(GShaders) do
    if GShaders[I].ProgramId <> 0 then
      glDeleteProgram(GShaders[I].ProgramId);
  SetLength(GShaders, 0);
  for I := 0 to High(GTexSlots) do
  begin
    if GTexSlots[I].TexA <> 0 then glDeleteTextures(1, @GTexSlots[I].TexA);
    if GTexSlots[I].TexB <> 0 then glDeleteTextures(1, @GTexSlots[I].TexB);
    {$IFDEF DARWIN}
    if GTexSlots[I].VAO <> 0 then glDeleteVertexArrays(1, @GTexSlots[I].VAO);
    {$ENDIF}
  end;
  SetLength(GTexSlots, 0);
  if GVBO <> 0 then glDeleteBuffers(1, @GVBO);
  if GVAO <> 0 then glDeleteVertexArrays(1, @GVAO);
  GVBO := 0;
  GVAO := 0;
  glFinish;
  GInitialized := False;
end;

initialization
  GShaderLogLock := TCriticalSection.Create;
  GShaderLogs := TStringList.Create;

finalization
  FreeAndNil(GShaderLogs);
  FreeAndNil(GShaderLogLock);

end.
