// The three finishes. `id` is the integer the shader switches on.
export const MATERIALS = [
  {
    id: 0,
    key: "graphite",
    name: "Graphite",
    description: "Brushed silver-grey, with a soft fold of light that travels as it turns.",
    envTint: [1.0, 1.0, 1.03],
    glow: "rgba(150, 158, 176, 0.20)",
    swatch: "linear-gradient(135deg, #f1f3f7 0%, #8e949f 50%, #2c2f36 100%)",
  },
  {
    id: 1,
    key: "ember",
    name: "Ember",
    description: "Burnt orange satin, warming to apricot along the crease.",
    envTint: [1.04, 1.0, 0.95],
    glow: "rgba(240, 96, 30, 0.24)",
    swatch: "linear-gradient(135deg, #ffd9b5 0%, #f1511a 50%, #7a1806 100%)",
  },
  {
    id: 2,
    key: "jade",
    name: "Jade",
    description: "Deep teal that opens into mint where the light catches it.",
    envTint: [0.96, 1.02, 1.0],
    glow: "rgba(20, 160, 138, 0.24)",
    swatch: "linear-gradient(135deg, #d4fff0 0%, #0c9a86 50%, #04372f 100%)",
  },
];
