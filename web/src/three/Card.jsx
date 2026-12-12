import { useEffect, useMemo, useRef } from "react";
import { useFrame, useThree } from "@react-three/fiber";
import * as THREE from "three";
import gsap from "gsap";
import { CARD_VERT } from "./shaders/common.glsl.js";
import { CARD_FRAG, CHIP_FRAG } from "./shaders/card.frag.js";
import { createCardGeometry, createChipGeometry, CARD_W, CARD_H, CARD_HALF_DEPTH, CHIP_W, CHIP_H } from "./cardGeometry.js";
import { createFrontTexture, createBackTexture, sampleName, sampleNumber } from "./cardTextures.js";
import { createDust, fillDust, DUST_LEAD, DUST_TRAVEL } from "./dust.js";

const CHIP_X = CARD_W / 2 - 0.30 - CHIP_W / 2;
const CHIP_Y = -0.06;
const STIFFNESS = 120;
const DAMPING = 15;
const REDUCED = typeof matchMedia !== "undefined" && matchMedia("(prefers-reduced-motion: reduce)").matches;

/**
 * The card: one solid mesh with the three-material shader, plus the chip.
 * Drag to turn it; it settles on whichever face is nearest. It rests still when idle
 * and leans a little toward the pointer.
 */
export default function Card({ material, stage, name, fx, onEngraved }) {
  const group = useRef();
  const { gl } = useThree();

  const envTint = useMemo(() => new THREE.Vector3(...material.envTint), []); // shared by both shaders
  const cardMaterial = useMemo(
    () =>
      new THREE.ShaderMaterial({
        vertexShader: CARD_VERT,
        fragmentShader: CARD_FRAG,
        uniforms: {
          uTime: { value: 0 },
          uFrom: { value: material.id },
          uTo: { value: material.id },
          uProg: { value: 0 },
          uFront: { value: createFrontTexture() },
          uBack: { value: createBackTexture() },
          uSize: { value: new THREE.Vector2(CARD_W, CARD_H) },
          uCharge: { value: 0 },
          uFlash: { value: 0 },
          uRipple: { value: 0 },
          uChipPos: { value: new THREE.Vector2(CHIP_X, CHIP_Y) },
          uEnvTint: { value: envTint },
        },
      }),
    []
  );
  const chipMaterial = useMemo(
    () =>
      new THREE.ShaderMaterial({
        vertexShader: CARD_VERT,
        fragmentShader: CHIP_FRAG,
        uniforms: { uChipSize: { value: new THREE.Vector2(CHIP_W, CHIP_H) }, uEnvTint: { value: envTint }, uGlow: { value: 0 } },
      }),
    []
  );
  const cardGeometry = useMemo(createCardGeometry, []);
  const chipGeometry = useMemo(createChipGeometry, []);

  // Rotation state lives outside React: it changes every frame.
  const motion = useRef({ locked: false, yaw: -18, pitch: 6, vYaw: 0, vPitch: 0, target: 0, drag: null, hoverX: 0, hoverY: 0, hx: 0, hy: 0, idle: 0, pulse: 0 });

  // Material change: wash the new shader across the card and nudge it round a little.
  const current = useRef(material.id);
  useEffect(() => {
    if (material.id === current.current) return;
    const u = cardMaterial.uniforms;
    gsap.killTweensOf(u.uProg);
    if (u.uProg.value > 0.5) u.uFrom.value = u.uTo.value; // interrupted mid-wash: commit to the nearer side
    u.uProg.value = 0;
    u.uTo.value = material.id;
    current.current = material.id;
    gsap.to(u.uProg, {
      value: 1, duration: REDUCED ? 0.01 : 1.5, ease: "power2.inOut",
      onComplete: () => { u.uFrom.value = material.id; u.uProg.value = 0; },
    });
    gsap.to(envTint, { x: material.envTint[0], y: material.envTint[1], z: material.envTint[2], duration: 1.2, ease: "power2.out" });
    if (!REDUCED) motion.current.vYaw += 150;
  }, [material]);

  // The name is not printed while it is typed. Once confirmed, a cloud of bright dust
  // gathers and settles into it one letter at a time (see useFrame).
  const dust = useMemo(createDust, []);
  const engrave = useRef(null);
  const reveal = useRef(null); // the card number, after activation
  const onEngravedRef = useRef(onEngraved);
  onEngravedRef.current = onEngraved;
  useEffect(() => {
    const front = cardMaterial.uniforms.uFront.value.userData;
    engrave.current = null;
    dust.visible = false;
    if (stage === "choose" || stage === "name") front.setName("");
    else if (stage === "engrave") {
      if (REDUCED) { front.setName(name); onEngravedRef.current?.(); return; }
      const sample = sampleName(name);
      const stagger = Math.min(0.24, Math.max(0.08, 2.2 / Math.max(sample.count, 1)));
      fillDust(dust, sample, stagger, { x: CHIP_X, y: CHIP_Y, w: CHIP_W, h: CHIP_H }, material.id);
      dust.visible = true;
      engrave.current = { t: 0, count: sample.count, stagger, total: DUST_LEAD + (sample.count - 1) * stagger + DUST_TRAVEL + 1.0, last: DUST_LEAD + sample.count * stagger };
    } else front.setName(name);
  }, [stage]);

  // Stage changes: face the viewer for naming and activation; celebrate on success.
  const stageRef = useRef(stage);
  useEffect(() => {
    const m = motion.current, u = cardMaterial.uniforms, chip = chipMaterial.uniforms;
    const previous = stageRef.current;
    stageRef.current = stage;
    m.locked = stage === "name" || stage === "engrave" || stage === "activate";
    if (m.locked) { m.drag = null; m.target = Math.round(m.yaw / 360) * 360; }
    if (stage === "active" && previous === "activate") {
      gsap.killTweensOf([u.uFlash, u.uRipple, chip.uGlow]);
      gsap.fromTo(u.uFlash, { value: 0.9 }, { value: 0, duration: 1.1, ease: "power2.out" });
      gsap.fromTo(u.uRipple, { value: 0.001 }, { value: 1, duration: 1.5, ease: "power2.out" });
      gsap.fromTo(chip.uGlow, { value: 1.6 }, { value: 0.22, duration: 2.2, ease: "power2.out" });
      // The powder returns: the hidden digits of the card number are made one by one.
      const front = u.uFront.value.userData;
      if (REDUCED) (front.setDigits(true), cardMaterial.uniforms.uBack.value.userData.setDigits(true));
      else {
        const sample = sampleNumber();
        fillDust(dust, sample, 0.085, { x: CHIP_X, y: CHIP_Y, w: CHIP_W, h: CHIP_H }, material.id);
        dust.visible = true;
        reveal.current = { t: -0.35, count: sample.count, stagger: 0.085, total: DUST_LEAD + sample.count * 0.085 + DUST_TRAVEL + 0.8 };
      }
      // No spin: the card takes one slow breath toward you and settles.
      if (!REDUCED) {
        gsap.killTweensOf(m, "pulse");
        gsap.timeline().to(m, { pulse: 1, duration: 0.45, ease: "power2.out" }).to(m, { pulse: 0, duration: 1.1, ease: "power2.inOut" });
      }
    }
    if (stage !== "active") { reveal.current = null; u.uFront.value.userData.setDigits(null); u.uBack.value.userData.setDigits(null); }
    if (stage === "choose") {
      gsap.to(chip.uGlow, { value: 0, duration: 0.8 });
      u.uFlash.value = 0; u.uRipple.value = 0;
    }
  }, [stage]);

  useEffect(() => {
    const el = gl.domElement, m = motion.current;
    let last = null, vel = { x: 0, y: 0 };
    const down = (e) => {
      if (m.locked) return;
      m.drag = { x: e.clientX, y: e.clientY, yaw: m.yaw, pitch: m.pitch };
      m.vYaw = m.vPitch = 0;
      last = { x: e.clientX, y: e.clientY, t: performance.now() }; vel = { x: 0, y: 0 };
      try { el.setPointerCapture(e.pointerId); } catch (_) {}
      el.style.cursor = "grabbing";
    };
    const move = (e) => {
      if (!m.drag) return;
      const now = performance.now(), dt = Math.max(now - last.t, 1);
      vel = { x: 0.6 * vel.x + 0.4 * ((e.clientX - last.x) / dt) * 1000, y: 0.6 * vel.y + 0.4 * ((e.clientY - last.y) / dt) * 1000 };
      last = { x: e.clientX, y: e.clientY, t: now };
      m.yaw = m.drag.yaw + (e.clientX - m.drag.x) * 0.42;
      m.pitch = 34 * Math.tanh((m.drag.pitch + (e.clientY - m.drag.y) * 0.3) / 34);
    };
    const up = () => {
      if (!m.drag) return;
      m.drag = null; el.style.cursor = "grab";
      const stale = performance.now() - last.t > 90;
      m.vYaw = stale ? 0 : THREE.MathUtils.clamp(vel.x * 0.42, -1100, 1100);
      m.vPitch = stale ? 0 : THREE.MathUtils.clamp(vel.y * 0.3, -400, 400);
      const near = Math.round(m.yaw / 180) * 180;
      m.target = THREE.MathUtils.clamp(Math.round((m.yaw + m.vYaw * 0.2) / 180) * 180, near - 360, near + 360);
    };
    const hover = (e) => {
      if (e.pointerType !== "mouse") return;
      m.hoverX = (e.clientX / window.innerWidth) * 2 - 1;
      m.hoverY = (e.clientY / window.innerHeight) * 2 - 1;
    };
    el.style.cursor = "grab"; el.style.touchAction = "none";
    el.addEventListener("pointerdown", down);
    el.addEventListener("pointermove", move);
    el.addEventListener("pointerup", up);
    el.addEventListener("pointercancel", up);
    window.addEventListener("pointermove", hover);
    return () => {
      el.removeEventListener("pointerdown", down); el.removeEventListener("pointermove", move);
      el.removeEventListener("pointerup", up); el.removeEventListener("pointercancel", up);
      window.removeEventListener("pointermove", hover);
    };
  }, [gl]);

  useFrame((state, delta) => {
    const m = motion.current, dt = Math.min(delta, 1 / 20);
    const charge = fx.current.charge;
    // The folds quicken as the card charges.
    cardMaterial.uniforms.uTime.value += REDUCED ? 0 : dt * (1 + charge * 7);
    cardMaterial.uniforms.uCharge.value = charge;
    if (stageRef.current === "activate") chipMaterial.uniforms.uGlow.value = charge * charge * 0.9;

    const en = engrave.current;
    if (en) {
      en.t += dt;
      dust.material.uniforms.uT.value = en.t;
      dust.material.uniforms.uScale.value = state.gl.domElement.height / (2 * Math.tan(THREE.MathUtils.degToRad(state.camera.fov / 2)));
      const ss = (a, b, x) => { const k = Math.min(1, Math.max(0, (x - a) / (b - a))); return k * k * (3 - 2 * k); };
      // The chip is the source: it glows for as long as grains are leaving it.
      chipMaterial.uniforms.uGlow.value = 0.9 * ss(0, DUST_LEAD, en.t) * (1 - ss(en.last, en.last + 0.6, en.t));
      const alphas = [];
      for (let i = 0; i < en.count; i++) {
        const arrive = DUST_LEAD + i * en.stagger + DUST_TRAVEL;
        alphas.push(ss(arrive - 0.25, arrive + 0.45, en.t));
      }
      const front = cardMaterial.uniforms.uFront.value.userData;
      if (en.t >= en.total) {
        engrave.current = null; dust.visible = false;
        front.setName(name);
        onEngravedRef.current?.();
      } else front.setName(name, { alphas, lift: ss(0, 0.7, en.t) });
    }

    const rv = reveal.current;
    if (rv) {
      rv.t += dt;
      dust.material.uniforms.uT.value = rv.t;
      dust.material.uniforms.uScale.value = state.gl.domElement.height / (2 * Math.tan(THREE.MathUtils.degToRad(state.camera.fov / 2)));
      const ss = (a, b, x) => { const k = Math.min(1, Math.max(0, (x - a) / (b - a))); return k * k * (3 - 2 * k); };
      const front = cardMaterial.uniforms.uFront.value.userData;
      if (rv.t >= rv.total) { reveal.current = null; dust.visible = false; (front.setDigits(true), cardMaterial.uniforms.uBack.value.userData.setDigits(true)); }
      else {
        const alphas = [];
        for (let i = 0; i < rv.count; i++) {
          const arrive = DUST_LEAD + i * rv.stagger + DUST_TRAVEL;
          alphas.push(ss(arrive - 0.25, arrive + 0.4, rv.t));
        }
        front.setDigits(alphas);
      }
    }

    if (!m.drag) {
      const steps = Math.max(1, Math.ceil(dt * 240)), h = dt / steps;
      for (let i = 0; i < steps; i++) {
        m.vYaw += (-STIFFNESS * (m.yaw - m.target) - DAMPING * m.vYaw) * h; m.yaw += m.vYaw * h;
        m.vPitch += (-STIFFNESS * m.pitch - DAMPING * m.vPitch) * h; m.pitch += m.vPitch * h;
      }
    }
    const idleGoal = 0; // the card rests still until it is touched
    m.idle += (idleGoal - m.idle) * Math.min(1, dt * 4);
    m.hx += ((m.drag ? 0 : m.hoverX) - m.hx) * Math.min(1, dt * 4);
    m.hy += ((m.drag ? 0 : m.hoverY) - m.hy) * Math.min(1, dt * 4);

    const t = state.clock.elapsedTime, k = m.idle;
    const yaw = m.yaw + Math.sin(t * 0.45) * 9 * k + m.hx * 10;
    const pitch = m.pitch + Math.cos(t * 0.6) * 4 * k + m.hy * 7;
    const g = group.current;
    g.rotation.set(THREE.MathUtils.degToRad(pitch), THREE.MathUtils.degToRad(yaw), THREE.MathUtils.degToRad(Math.sin(t * 0.37) * 1.2 * k));
    // Under charge the card lifts toward the viewer and trembles very slightly.
    const tremble = REDUCED ? 0 : charge * charge * 0.006;
    g.position.set(Math.sin(t * 61.0) * tremble, Math.sin(t * 0.8) * 0.05 * k + Math.cos(t * 53.0) * tremble, charge * 0.16 + m.pulse * 0.22);
    g.rotation.x += THREE.MathUtils.degToRad(-7 * charge - 3 * m.pulse);
  });

  return (
    <group ref={group}>
      <mesh geometry={cardGeometry} material={cardMaterial} />
      <primitive object={dust} />
      <mesh geometry={chipGeometry} material={chipMaterial} position={[CHIP_X, CHIP_Y, CARD_HALF_DEPTH - 0.002]} />
    </group>
  );
}
