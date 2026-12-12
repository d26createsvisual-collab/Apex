import { Canvas, useFrame, useThree } from "@react-three/fiber";
import * as THREE from "three";
import Card from "./Card.jsx";
import { CARD_W } from "./cardGeometry.js";

const FOV = 26;
const CARD_Y = 0.42;

/**
 * Keeps the card the same apparent size: framed by width on phones, by height on wide
 * screens. The card holds one position, near the top; the camera only moves in a
 * little while the name is engraved.
 */
function Rig({ stage }) {
  const { camera, size } = useThree();
  useFrame((_, delta) => {
    const aspect = size.width / size.height;
    const half = Math.tan(THREE.MathUtils.degToRad(FOV / 2));
    const close = stage === "engrave" ? 0.84 : 1;
    const fitWidth = (CARD_W * 1.32) / (2 * half * aspect);
    const fitHeight = (CARD_W * 0.63 * 2.45) / (2 * half);
    const z = Math.max(fitWidth, fitHeight) * close;
    // The card rides at 42% of the height (see --card-y in styles.css), not the exact middle.
    const y = -(0.5 - CARD_Y) * 2 * z * half;
    const k = Math.min(1, delta * 2.5);
    camera.position.z += (z - camera.position.z) * (camera.userData.ready ? k : 1);
    camera.position.y += (y - camera.position.y) * k;
    camera.userData.ready = true;
  });
  return null;
}

export default function Scene({ material, stage, name, fx, onEngraved }) {
  return (
    <Canvas
      dpr={[1, 2]}
      resize={{ offsetSize: true }} /* measure layout size, so the scaled handset does not confuse it */
      camera={{ fov: FOV, position: [0, 0, 9], near: 0.1, far: 60 }}
      gl={{ antialias: true, alpha: true, powerPreference: "high-performance" }}
      onCreated={({ gl }) => { gl.toneMapping = THREE.NoToneMapping; gl.setClearColor(0x000000, 0); }}
    >
      <Rig stage={stage} />
      <Card material={material} stage={stage} name={name} fx={fx} onEngraved={onEngraved} />
    </Canvas>
  );
}
