// Arasaka-Corp HUD shader para Ghostty (X11, estático): viñeta + esquinas que indican el foco.
// Sin barrido ni pulso: solo el texto netrunner usa iTime (se apaga a los 15 s); con la animación desactivada no se redibuja cada fotograma.
// Colors matched to ~/.config/omarchy/themes/arasaka-corp/colors.toml


// Estado "netrunner" dibujado con una fuente de puntos 5x7 (el CSS de GTK lo dejaba casi invisible bajo la terminal translúcida).
const int FONT[126] = int[126](0,0,0,0,0,0,0,0,0,17,17,21,21,10,0,0,14,17,31,16,14,12,4,4,4,4,4,14,0,0,14,17,16,17,14,0,0,14,17,17,17,14,0,0,26,21,21,21,21,0,0,22,25,17,17,17,8,8,28,8,8,9,6,0,0,22,25,16,16,16,0,0,17,17,17,19,13,0,0,0,0,0,12,12,30,17,17,30,17,17,30,0,0,14,1,15,17,15,16,16,22,25,17,17,17,0,0,30,17,30,16,16,0,0,15,16,14,1,30,4,0,12,4,4,4,14);
const int MSG[43] = int[43](1,2,3,4,5,6,2,0,7,2,8,9,10,7,7,2,9,11,0,12,9,2,13,4,14,0,15,9,5,8,5,4,5,3,16,0,5,7,3,17,7,2,11);
const int MSG_LEN = 43;
const int MSG_SPLIT = 19; // desde aquí el texto va en cian

// Devuelve 1.0 si el píxel pertenece a una letra; "tail" = 1.0 si es del tramo cian.
float netrunnerText(vec2 fragCoord, vec2 res, out float tail) {
    tail = 0.0;
    float sc = (res.x > 1400.0) ? 3.0 : 2.0;      // tamaño del punto en píxeles
    float textW = float(MSG_LEN) * 6.0 * sc;
    vec2 origin = vec2(res.x - 72.0 - textW, 22.0); // a la izquierda de la esquina HUD inferior derecha
    if (origin.x < 8.0) return 0.0;                 // ventana demasiado angosta
    vec2 l = (fragCoord - origin) / sc;
    if (l.x < 0.0 || l.y < 0.0 || l.y >= 7.0 || l.x >= float(MSG_LEN) * 6.0) return 0.0;
    int dx = int(l.x);
    int ci = dx / 6;
    int gx = dx - ci * 6;
    if (gx > 4) return 0.0;
    int gy = 6 - int(l.y);
    int bits = FONT[MSG[ci] * 7 + gy];
    tail = (ci >= MSG_SPLIT) ? 1.0 : 0.0;
    return float((bits >> (4 - gx)) & 1);
}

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
    // Estado "netrunner" abajo a la derecha
    if (fragCoord.y < 40.0) {
        float tail;
        float t = netrunnerText(fragCoord, res, tail);
        if (t > 0.0) {
            vec3 tint = mix(vec3(0.847, 0.361, 0.376), vec3(0.365, 0.957, 0.996), tail); // #D85C60 / #5DF4FE
            // visible los primeros 15 s y se desvanece hasta los 16 s (se aprecia en el primer redibujado posterior)
            float fade = 0.92 * (1.0 - smoothstep(15.0, 16.0, iTime));
            color = mix(color, tint, fade);
            outAlpha = max(outAlpha, fade);
        }
    }

    fragColor = vec4(color, outAlpha);
}
