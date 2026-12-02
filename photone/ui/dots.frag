#version 440
// A dot of the wheel (dots.vert): a disc of its color. The dots lie thick, so they are drawn
// twice: first all of them a little larger and dark (`ink`), then all of them in color; what
// shows of the dark ones is an outline round the cloud and round each dot that stands alone.
// (The owner likes it so, 2026-11-17. On the test chart, whose colors lie in rows, the dark
// shows between the rows as rings: that is the chart. A rim on each dot in one layer was
// tried: where dots lie thick, the sliver that shows of each is its rim, and the cloud is black.)
layout(location = 0) in vec2 corner;
layout(location = 1) in vec2 which;
layout(location = 2) in vec3 color;
layout(location = 3) in float seen;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {  // must match dots.vert exactly
    mat4 qt_Matrix;
    float qt_Opacity;
    float linearOut;
    float count;
    float span;
    float radius;
    float low;
    float high;
    float ink;
    float plus;
    float fade;
    float pinRange;
    float pinCore;
    float pinLow;
    float pinHigh;
    float turn;
    vec2 middle;
    vec2 pinFrom;
    vec2 across;
    vec2 wasFrom;
    vec4 wasPin;
};
layout(binding = 1) uniform sampler2D colors;

void main() {
    vec2 between = abs(which - floor(which + 0.5));
    float far = length(corner);
    if (max(between.x, between.y) > 0.001) discard;  // not a dot
    if (plus > 0.5) {  // a dark + of 1 px lines, its arms half a pixel short of the square it is drawn in
        // (dots.vert puts it on a pixel's middle); see-through (Wheel.qml: its layer's opacity)
        vec2 at = abs(corner) * radius;
        if (min(at.x, at.y) > 0.5 || max(at.x, at.y) > radius - 0.5) discard;
        fragColor = vec4(0.0, 0.0, 0.0, 1.0) * seen * qt_Opacity;
        return;
    }
    if (far > 1.0) discard;  // beyond its edge
    float cover = (1.0 - smoothstep(1.0 - 1.5 / radius, 1.0, far)) * seen * qt_Opacity;
    fragColor = ink > 0.5 ? vec4(0.0, 0.0, 0.0, 0.7) * cover : vec4(color, 1.0) * cover;
}
