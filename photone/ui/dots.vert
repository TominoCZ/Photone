#version 440
// The wheel's dots: one for every pixel of a small render of the photo that carries each
// pixel's color as numbers (pipeline.frag, scope 8 and 9). The mesh is a grid of twice as many
// points across and down as there are dots: every other square of it is a dot, moved here to
// where its color lies on the wheel; the squares in between tie neighbors together and are
// not drawn (dots.frag). Nothing is read back and nothing is counted: the dots are the
// photo's colors of this very frame.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 corner;  // within the dot: -1..1 both ways
layout(location = 1) out vec2 which;   // which dot: whole numbers inside one, not in between
layout(location = 2) out vec3 color;
layout(location = 3) out float seen;  // how much it shows: less where a selected pin does not reach
layout(std140, binding = 0) uniform buf {  // must match dots.frag exactly
    mat4 qt_Matrix;
    float qt_Opacity;
    float linearOut;  // as in pipeline.frag
    float count;      // dots a side
    float span;       // how much chroma the item is across (wheel.frag)
    float radius;     // of a dot, in pixels
    float low;        // the working range: only colors this light
    float high;
    float ink;        // 1: the dot is drawn dark and see-through: the ground the colored ones lie on
    float plus;       // 1: a + where a color was before the pins (`colors`), if its dot (`after`) is elsewhere
    float fade;       // 0…1: a pin is selected: each dot shows as much as it changes that color
    float pinRange;   // and that pin (edit.pin_weight)
    float pinCore;
    float pinLow;
    float pinHigh;
    float turn;       // 0…1: how far from the pin selected before (wasFrom, wasPin) to this one
    vec2 middle;      // the a, b in the middle of the item
    vec2 pinFrom;
    vec2 across;      // the item's size in pixels
    vec2 wasFrom;
    vec4 wasPin;      // range, core, low, high
};
layout(binding = 1) uniform sampler2D colors;
layout(binding = 2) uniform sampler2D after;
layout(binding = 3) uniform sampler2D start;
#include "oklab.glsl"

// How much a dot shows while a pin (range, core, low, high) is selected: as much as the pin
// changes the color the dot had before the pins. edit.pin_weight (pipeline.frag pinWeight); BAND 0.05.
float reached(vec3 was, vec2 from, vec4 pin) {
    float w = 1.0 - smoothstep(pin.y, pin.x, distance(was.yz, from));
    if (pin.z > 0.0) w *= smoothstep(pin.z - 0.05, pin.z + 0.05, was.x);
    if (pin.w < 1.0) w *= 1.0 - smoothstep(pin.w - 0.05, pin.w + 0.05, was.x);
    // What it does not change: very faint, still there (the owner's wish). (Faint: the dots
    // lie on one another by the hundreds, and at 0.1 each they added up to near solid.
    // The dark ground under them fades with them: the owner did not like it going sooner.)
    w = 1.0 - cos(w * 1.5707963);  // eased in: what it changes a little is faint too (the owner's pick)
    return mix(0.03, 1.0, w);
}

void main() {
    vec2 point = floor(qt_MultiTexCoord0 * (2.0 * count - 1.0) + 0.5);
    which = floor(point * 0.5);
    corner = (point - 2.0 * which) * 2.0 - 1.0;
    vec4 texel = textureLod(colors, (which + 0.5) / count, 0.0);
    // (a and b as they are, below zero too: with a half added, as it was until 2026-11-17,
    // half floats kept them only to 0.0005, and seen closely the dots stood in a grid.)
    vec3 lab = texel.rgb;
    // Not of the photo (beyond its frame) or not of the working range: a dot of no size.
    bool shown = texel.a > 0.5 && lab.x >= low && lab.x <= high;
    vec2 place = across * 0.5 + (lab.yz - middle) * vec2(1.0, -1.0) / span * across.y;
    if (plus > 0.5) {  // a color that has not moved has no cross: its dot covers its start
        vec2 now = textureLod(after, (which + 0.5) / count, 0.0).yz;
        shown = shown && length((now - lab.yz) / span * across.y) > 1.0;
    }
    seen = 1.0;
    if (fade > 0.0) {
        vec3 was = textureLod(start, (which + 0.5) / count, 0.0).xyz;
        seen = reached(was, pinFrom, vec4(pinRange, pinCore, pinLow, pinHigh));
        if (turn < 1.0) seen = mix(reached(was, wasFrom, wasPin), seen, turn);  // from the pin selected before
        seen = mix(1.0, seen, fade);  // (fade: gliding in as the pin is selected)
    }
    vec3 c = clamp(TO_SRGB * fromRoots(LAB_TO_ROOTS * lab), 0.0, 1.0);
    color = linearOut > 0.5 ? c : encode(c);
    // A + stands on the middle of a pixel, so that its lines are one pixel thick, not two half-lit.
    if (plus > 0.5) place = floor(place) + 0.5;
    gl_Position = qt_Matrix * vec4(place + corner * (shown ? radius : 0.0), 0.0, 1.0);
}
