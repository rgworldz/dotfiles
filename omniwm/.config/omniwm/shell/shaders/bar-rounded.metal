// Rounded, glass-style Workspace Bar background.
// values: x = corner radius, y = horizontal inset, z = vertical inset, w = opacity
float4 shade(float2 uv, constant OmniShader& shader) {
    float2 size = max(shader.size, float2(1.0));
    float2 inset = float2(max(shader.values.y, 0.0), max(shader.values.z, 0.0));
    float2 hsize = max(size * 0.5 - inset, float2(0.0));
    float radius = clamp(shader.values.x, 0.0, min(hsize.x, hsize.y));
    float2 q = abs(uv * size - size * 0.5) - hsize + radius;
    float distance = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float opacity = clamp(shader.values.w, 0.0, 1.0);

    float outer = clamp(0.5 - distance * shader.scale, 0.0, 1.0);
    float inner = clamp(0.5 - (distance + 1.0) * shader.scale, 0.0, 1.0);
    float ring = max(0.0, outer - inner);

    float4 tint = shader.colors[omni_surface];
    float4 rim = shader.colors[omni_foreground];

    // Frosted tint with a soft top sheen and a diagonal reflection.
    float sheen = pow(clamp(1.0 - uv.y, 0.0, 1.0), 2.2) * 0.10;
    float diagonal = smoothstep(0.42, 0.0, abs(uv.x * 0.30 + uv.y - 0.62)) * 0.045;
    float3 rgb = tint.rgb + sheen + diagonal;
    float alpha = outer * tint.a * 0.62;

    // Bright glass rim, strongest along the top edge.
    float topWeight = mix(0.35, 1.0, clamp(1.0 - uv.y, 0.0, 1.0));
    rgb = mix(rgb, rim.rgb, ring * rim.a * topWeight * 0.35);
    alpha = max(alpha, ring * rim.a * topWeight * 0.35);

    // Soft shadow under the pill, within the bar's own bounds.
    float shadow = (1.0 - outer) * exp(-clamp(distance, 0.0, 40.0) / 7.0) * 0.32;
    rgb = mix(rgb - shadow, rgb, outer);

    return float4(rgb, max(alpha, shadow) * opacity);
}
