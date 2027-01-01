pragma Singleton
import QtQuick
import "."

/**
 * An app's own palette for the Kante style, without a look: every role of KantePalette, derived
 * from brightness, accent and tone. Cheap enough to run once per frame while an accent fades.
 * Apps reach it through KanteStyle.makePalette, not here.
 *
 *   brightness ─► Kante's dark or light roles
 *   tone ───────► the surfaces take its hue, each at its old luminance, so text on them reads
 *                 as before (worked out once per tone)
 *   accent ─────► fill, ink on it, accent text, focus, selection; moved in lightness until
 *                 they read (hue kept). On a light ground the fill, like Kante's yellow on
 *                 Leinen, only has to stand out as far as that does; its label carries it.
 */
QtObject {
    id: maker

    // Above WCAG's 4.5 and 3 by what rounding to 8 bit may take away.
    readonly property real textRatio: 4.55
    readonly property real markRatio: 3.05
    // Below Kante's own light fill by the rounding of a tinted ground, so that its yellow stays.
    readonly property real ownRounding: 0.995
    // Above the least seen difference of two states by what rounding to 8 bit takes away.
    readonly property real seenRounding: 0.005
    // A selected row is a quiet ground: the accent's hue, never more saturated than this.
    readonly property real selectionSaturation: 0.35
    // Halvings of the lightness until a tinted surface has its old luminance (finer than 8 bit).
    readonly property int steps: 12
    readonly property var surfaceRoles: ["ground", "card", "sunken", "dialog", "glass", "glassDense"]
    readonly property var colourText: /^#([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i

    // Worked out once: Kante's roles as plain objects, and the last tinted one per brightness.
    readonly property var _cache: ({})

    /** See KanteStyle.makePalette. */
    function make(brightness, accent, tone) {
        const light = brightness === KanteStyle.Brightness.Light
        const out = Object.assign({}, _toned(light, tone))
        out.light = light

        const colour = _accentOf(accent)
        if (colour === null) {
            return out
        }
        _paint(out, colour)
        return out
    }

    // The accent's roles in `out`, whose surfaces stand already.
    function _paint(out, colour) {
        out.selection = _atLuminance(colour.hslHue, Math.min(colour.hslSaturation, selectionSaturation),
                                     KanteStyle.relLum(out.selection), 1)

        // Accent text and focus lie on every surface.
        const dialog = Qt.tint(out.ground, out.dialog)
        const grounds = [out.ground, Qt.tint(out.ground, out.card), Qt.tint(out.ground, out.sunken),
                         dialog, Qt.tint(dialog, out.card), Qt.tint(out.ground, out.glass), out.selection]
        let text = colour
        for (const ground of grounds) {
            text = KanteStyle.readable(text, ground, textRatio)
        }
        out.accentText = text
        out.focus = text

        // The fill stands out from the ground (a bar, a mark) and carries a label. On a dark
        // ground the label stays dark, as in Kante: banners and stickers count on it.
        const under = grounds.slice(0, 5)
        let fill = _standOut(colour, under, out.light ? _lightFloor("accent") : markRatio)
        const ink = _inkFor(out.light, fill)
        fill = KanteStyle.readable(fill, ink, textRatio)
        out.accent = fill
        out.accentForeground = ink

        // One and two steps away from the label; on a light ground never fainter than Kante's.
        const hoverFloor = out.light ? _lightFloor("accentHover") : markRatio
        const pressedFloor = out.light ? _lightFloor("accentPressed") : markRatio
        out.accentHover = _state(ink, [fill], 0.05, under, hoverFloor)
        out.accentPressed = _state(ink, [fill, out.accentHover], 0.1, under, pressedFloor)
    }

    // A state is one or two `step`s from the label, seen against `others` (the fill first, for
    // pressed also hover). Where one step is not (the floor takes it back, white or black ends
    // it, a saturated red hardly changes), one towards the label as far as it still reads, else
    // twice as far.
    function _state(ink, others, step, grounds, floor) {
        // Seen: half of what Kante's own hover differs from its fill, or more.
        const kante = KantePalette.light
        const seen = (1 + KanteStyle.contrastOf(kante.accentHover, kante.accent)) / 2 + seenRounding

        let state = others[0]
        for (const move of [step, -step, 2 * step, -2 * step, 3 * step, -3 * step]) {
            state = _standOut(KanteStyle.awayFrom(others[0], ink, move), grounds, floor)
            state = KanteStyle.readable(state, ink, textRatio)
            if (others.every(other => KanteStyle.contrastOf(state, other) >= seen)) {
                break
            }
        }
        return state
    }

    function _standOut(colour, grounds, ratio) {
        let out = colour
        for (const ground of grounds) {
            out = KanteStyle.readable(out, ground, ratio)
        }
        return out
    }

    // How far Kante's own light fill of a state ("accent", "accentHover" …) stands out from the
    // ground it is faintest on: about 1.3:1 for the yellow on Leinen.
    function _lightFloor(role) {
        if (!_cache[role]) {
            const kante = KantePalette.light
            const dialog = Qt.tint(kante.ground, kante.dialog)
            const grounds = [kante.ground, Qt.tint(kante.ground, kante.card),
                             Qt.tint(kante.ground, kante.sunken), dialog]
            _cache[role] = ownRounding * Math.min(...grounds.map(g => KanteStyle.contrastOf(kante[role], g)))
        }
        return _cache[role]
    }

    // On a light ground: the dark ink where it reads as the fill stands, else the light one, which
    // darkens the fill further (lightening it would lose it against the ground).
    function _inkFor(light, fill) {
        const dark = KantePalette.dark.accentForeground
        if (!light || KanteStyle.contrastOf(fill, dark) >= textRatio) {
            return dark
        }
        return KantePalette.light.onState
    }

    // A name of the palette's accents, "#rrggbb" or a colour; null for anything else (and for a
    // fully transparent one, as an unset colour is), which keeps Kante's accent.
    function _accentOf(accent) {
        const named = KantePalette.ownAccents[accent]
        if (named !== undefined) {
            return Qt.color(named)
        }
        const text = typeof accent === "string"
        if (accent === undefined || accent === null || (text && !colourText.test(accent))) {
            return null
        }
        const colour = text ? Qt.color(accent) : accent
        return colour.a > 0 ? Qt.rgba(colour.r, colour.g, colour.b, 1) : null
    }

    function _kante(light) {
        const key = light ? "light" : "dark"
        if (!_cache[key]) {
            const set = light ? KantePalette.light : KantePalette.dark
            const roles = {}
            for (const role in set) {
                if (role !== "objectName" && typeof set[role] !== "function") {
                    roles[role] = set[role]
                }
            }
            _cache[key] = roles
        }
        return _cache[key]
    }

    // Kante's roles with the surfaces in the tone's hue; an unknown tone keeps them.
    function _toned(light, tone) {
        const roles = _kante(light)
        const tones = KantePalette.ownTones[tone]
        if (tones === undefined) {
            return roles
        }
        const key = light ? "lightTone" : "darkTone"
        if (_cache[key] && _cache[key].tone === tone) {
            return _cache[key].roles
        }

        const colour = Qt.color(light ? tones.light : tones.dark)
        const out = Object.assign({}, roles)
        for (const role of surfaceRoles) {
            out[role] = _atLuminance(colour.hslHue, colour.hslSaturation, KanteStyle.relLum(roles[role]),
                                     roles[role].a)
        }
        _cache[key] = { tone: tone, roles: out }
        return out
    }

    // The colour of `hue` and `saturation` with the relative luminance `target`.
    function _atLuminance(hue, saturation, target, alpha) {
        const h = Math.max(0, hue)
        let low = 0, high = 1
        for (let i = 0; i < steps; i++) {
            const mid = (low + high) / 2
            if (KanteStyle.relLum(Qt.hsla(h, saturation, mid, 1)) < target) {
                low = mid
            } else {
                high = mid
            }
        }
        return Qt.hsla(h, saturation, (low + high) / 2, alpha)
    }
}
