import { useCallback, useEffect, useRef, useState } from "react";
import Scene from "./three/Scene.jsx";
import { MATERIALS } from "./materials.js";

const MAX_NAME = 24;
const buzz = (pattern) => { try { navigator.vibrate && navigator.vibrate(pattern); } catch (_) {} };

/**
 * Stages: choose -> name -> engrave -> activate -> active.
 * `fx` carries the per-frame swipe progress to the WebGL scene without re-rendering React.
 */
export default function App() {
  const [index, setIndex] = useState(0);
  const [stage, setStage] = useState("choose");
  const [name, setName] = useState("");
  const [holding, setHolding] = useState(false);
  const material = MATERIALS[index];

  const fx = useRef({ charge: 0 });
  const swipe = useRef(null);
  const autoRef = useRef(false);
  const stageRef = useRef(stage);
  const track = useRef(null);
  stageRef.current = stage;

  const select = useCallback((i) => setIndex(((i % MATERIALS.length) + MATERIALS.length) % MATERIALS.length), []);

  useEffect(() => {
    const onKey = (e) => {
      if (stageRef.current !== "choose") return;
      if (e.key === "ArrowRight") select(index + 1);
      if (e.key === "ArrowLeft") select(index - 1);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [index, select]);

  // Swipe-to-activate: the charge follows the thumb, and springs back if it is let go early.
  // `swipe.current` = thumb progress 0..1 while dragging, null otherwise; `auto` finishes it for keyboards.
  useEffect(() => {
    let raf, last = performance.now(), lastTick = 0;
    const loop = (now) => {
      const dt = Math.min((now - last) / 1000, 0.05); last = now;
      const f = fx.current;
      if (stageRef.current === "activate") {
        if (autoRef.current) f.charge = Math.min(1, f.charge + dt / 1.1);
        else if (swipe.current != null) f.charge += (swipe.current - f.charge) * Math.min(1, dt * 20);
        else f.charge = Math.max(0, f.charge - dt * 2.6);
        if (Math.abs(f.charge - lastTick) > 0.08) { lastTick = f.charge; buzz(4); }
        if (f.charge >= 0.97) {
          f.charge = 1; swipe.current = null; autoRef.current = false; setHolding(false);
          buzz([20, 40, 60]);
          setStage("active");
        }
      } else {
        f.charge = Math.max(0, f.charge - dt * 2.5);
      }
      if (track.current) track.current.style.setProperty("--p", f.charge.toFixed(4));
      raf = requestAnimationFrame(loop);
    };
    raf = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(raf);
  }, []);

  const grab = useRef(null);
  const swipeDown = (e) => {
    // The handset may be drawn scaled, so measure the thumb in the same on-screen pixels as the track.
    const rect = track.current.getBoundingClientRect();
    const travel = rect.width - 56 * (rect.width / track.current.offsetWidth);
    grab.current = { x: e.clientX, from: fx.current.charge, travel };
    swipe.current = fx.current.charge; setHolding(true);
    e.currentTarget.setPointerCapture?.(e.pointerId);
  };
  const swipeMove = (e) => {
    if (!grab.current) return;
    const g = grab.current;
    swipe.current = Math.min(1, Math.max(0, g.from + (e.clientX - g.x) / g.travel));
  };
  const swipeUp = () => { grab.current = null; swipe.current = null; setHolding(false); };

  // Larger screens show the concept as a handset on a white page. The handset keeps its true
  // 390 x 844 layout and is scaled to occupy about four fifths of the page height.
  useEffect(() => {
    const fit = () => {
      const s = Math.min(2, (window.innerHeight * 0.8) / 870, (window.innerWidth * 0.86) / 416);
      document.documentElement.style.setProperty("--fit", s.toFixed(4));
    };
    fit();
    window.addEventListener("resize", fit);
    return () => window.removeEventListener("resize", fit);
  }, []);

  const onEngraved = useCallback(() => setStage((s) => (s === "engrave" ? "activate" : s)), []);
  const restart = () => { setStage("choose"); setName(""); };
  const first = name.trim().split(/\s+/)[0];

  return (
    <div className="phone">
    <i className="key k1" /><i className="key k2" /><i className="key k3" /><i className="key k4" />
    <div className="device">
      <div className="status" aria-hidden="true">
        <b>9:41</b>
        <span>
          <svg viewBox="0 0 18 12"><rect x="0" y="8" width="3" height="4" rx="0.8" /><rect x="5" y="5.5" width="3" height="6.5" rx="0.8" /><rect x="10" y="3" width="3" height="9" rx="0.8" /><rect x="15" y="0" width="3" height="12" rx="0.8" /></svg>
          <svg viewBox="0 0 17 12"><path d="M8.5 2.6c2.3 0 4.4.9 6 2.4l1.1-1.2A10.3 10.3 0 0 0 8.5 1 10.3 10.3 0 0 0 1.4 3.8L2.5 5a8.6 8.6 0 0 1 6-2.4Zm0 3.5c1.4 0 2.6.5 3.6 1.4l1.1-1.2a6.9 6.9 0 0 0-9.4 0l1.1 1.2c1-.9 2.2-1.4 3.6-1.4Zm0 3.4c-.7 0-1.3.3-1.8.7l1.8 1.9 1.8-1.9c-.5-.4-1.1-.7-1.8-.7Z" /></svg>
          <svg viewBox="0 0 27 12"><rect x="0.5" y="0.5" width="22" height="11" rx="3.4" fill="none" stroke="currentColor" opacity="0.4" /><rect x="2" y="2" width="19" height="8" rx="2" /><rect x="24" y="4" width="2" height="4" rx="1" opacity="0.45" /></svg>
        </span>
      </div>
    <div className={`stage stage-${stage}`} style={{ "--glow": material.glow }}>
      <div className="backdrop" aria-hidden="true" />
      <div className="canvas">
        <Scene material={material} stage={stage} name={name} fx={fx} onEngraved={onEngraved} />
      </div>

      <header className="top">
        {(stage === "name" || stage === "activate") && (
          <button className="back" aria-label="Back" onClick={() => { if (stage === "name") { setStage("choose"); setName(""); } else setStage("name"); }}>
            <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M14.5 5.5 8 12l6.5 6.5" /></svg>
          </button>
        )}
      </header>

      {stage === "choose" && (
        <section className="flow" key="choose">
          <div className="head">
            <h1>Choose your material.</h1>
            <p>Drag the card to see how it catches the light.</p>
          </div>
          <div className="foot">
            <div className="material" key={material.key}>
              <h2>{material.name}</h2>
              <p>{material.description}</p>
            </div>
            <div className="picker" role="radiogroup" aria-label="Card material">
              {MATERIALS.map((m, i) => (
                <button key={m.key} role="radio" aria-checked={i === index} aria-label={m.name} className="swatch" onClick={() => select(i)}>
                  <i style={{ background: m.swatch }} />
                </button>
              ))}
            </div>
            <button className="cta" onClick={() => setStage("name")}>Continue with {material.name}</button>
          </div>
        </section>
      )}

      {stage === "name" && (
        <form className="flow" key="name" onSubmit={(e) => { e.preventDefault(); if (name.trim()) { document.activeElement?.blur?.(); setStage("engrave"); } }}>
          <div className="head">
            <h1>Add your name.</h1>
            <p>We’ll print it on the front of your {material.name} card.</p>
            <input
              id="cardholder-name" type="text" value={name} maxLength={MAX_NAME} autoFocus autoComplete="off" spellCheck="false"
              placeholder="Full name" aria-label="Name on card" enterKeyHint="done"
              onChange={(e) => setName(e.target.value)}
            />
          </div>
          <div className="foot">
            <button type="submit" className="cta" disabled={!name.trim()}>Print my name</button>
          </div>
        </form>
      )}

      {stage === "engrave" && (
        <section className="flow" key="engrave" aria-live="polite">
          <div className="head">
            <h1>Made for {first}.</h1>
          </div>
        </section>
      )}

      {stage === "activate" && (
        <section className="flow" key="activate">
          <div className="head">
            <h1>Activate your card.</h1>
            <p>{holding ? "Keep going." : "Swipe across to switch it on."}</p>
          </div>
          <div className="foot">
            <div
              ref={track} className={`swipe ${holding ? "is-held" : ""}`} role="slider" tabIndex={0}
              aria-label="Swipe to activate your card" aria-valuemin={0} aria-valuemax={100} aria-valuenow={0}
              onPointerDown={swipeDown} onPointerMove={swipeMove} onPointerUp={swipeUp} onPointerCancel={swipeUp}
              onKeyDown={(e) => { if (e.key === "Enter" || e.key === " " || e.key === "ArrowRight") { e.preventDefault(); autoRef.current = true; } }}
              onContextMenu={(e) => e.preventDefault()}
            >
              <i className="fill" />
              <span>Swipe to activate</span>
              <b className="thumb" aria-hidden="true">
                <svg viewBox="0 0 24 24"><path d="M5 12h13M13 6l6 6-6 6" /></svg>
              </b>
            </div>
          </div>
        </section>
      )}

      {stage === "active" && (
        <section className="flow" key="active">
          <div className="head">
            <h1>Your card is active.</h1>
            <p>You’re all set, {first}. Drag the card to turn it over.</p>
          </div>
          <div className="foot">
            <p className="note" aria-live="polite">Design prototype. This button restarts the demo.</p>
            <button className="cta" onClick={restart}>Add to wallet</button>
          </div>
        </section>
      )}
    </div>
    </div>
    </div>
  );
}
