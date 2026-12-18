// Arasaka-Corp HUD shader para Ghostty (X11, estático): viñeta + esquinas que indican el foco.
// Sin barrido ni pulso: no depende de iTime, así que no hace falta redibujar cada fotograma.
// Colors matched to ~/.config/omarchy/themes/arasaka-corp/colors.toml

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord / iResolution.xy;
    vec4 center = texture(iChannel0, uv);
    vec3 color = center.rgb;
    vec3 hudRed = vec3(0.984, 0.188, 0.282); // #FB3048

    // Viñeta carmesí en los bordes
    vec2 centered = uv - 0.5;
    float dist = dot(centered, centered);
    vec3 vignetteTint = vec3(0.72, 0.11, 0.14); // #B81D24
    float edgeMask = smoothstep(0.16, 0.70, dist);
    color = mix(color, color * 0.84 + vignetteTint * 0.06, edgeMask * 0.6);

    // Esquinas HUD: activa = grandes y brillantes; inactiva = pequeñas y tenues
    vec2 res = iResolution.xy;
    vec2 q = min(fragCoord, res - fragCoord);
    float outAlpha = center.a;
    if (q.x <= 54.0 && q.y <= 54.0) {
        float f = (iFocus > 0) ? 1.0 : 0.0;
        float pad = 10.0;
        float len = mix(14.0, 44.0, f);
        float thick = mix(1.0, 2.5, f);
        bool inCorner = q.x >= pad && q.y >= pad &&
            ((q.x <= pad + len && q.y <= pad + thick) || (q.x <= pad + thick && q.y <= pad + len));
        if (inCorner) {
            float strength = mix(0.14, 0.85, f);
            color = mix(color, hudRed, strength);
            outAlpha = max(outAlpha, strength);
        }
    }
    fragColor = vec4(color, outAlpha);
}
