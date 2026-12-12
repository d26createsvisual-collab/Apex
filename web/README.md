# Card materials

A 3D credit card with a custom GLSL silk-fold material in three finishes: Graphite, Ember and Jade.
Design prototype only. Every name and number on the card is fictional.

## Run

```
npm install
npm run dev      # local preview
npm run build    # static build in dist/
```

## Structure

```
src/
  App.jsx                    preview screen: headline, material picker, CTA
  materials.js               the three finishes (names, copy, light tint)
  styles.css
  three/
    Scene.jsx                canvas and camera framing
    Card.jsx                 card mesh, chip, drag/idle motion, material transition
    cardGeometry.js          extruded, bevelled card and chip geometry
    cardTextures.js          etched marks and magnetic stripe, drawn to canvas masks
    shaders/
      common.glsl.js         noise, flow field, procedural studio lighting, tone mapping
      card.frag.js           the silk material and its three palettes, the transition, the chip
```

## Shaders

All shader code is original. It uses standard, unencumbered techniques: iterated-sine
a warped, view-dependent fold function mapped through a four-stop tone ramp for the
satin faces, analytic rectangular area lights for the studio reflections on the edges
and chip, and ACES tone mapping. No Shadertoy or third-party shader source is included.
