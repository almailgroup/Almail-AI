import { useEffect, useRef } from "react";
import { FRAGMENT, type Scene, SCENES, VERTEX } from "../lib/scenes";
import { useMediaQuery } from "../lib/useMediaQuery";

interface BackgroundProps {
  scene: Scene;
  /** Fainter, for when there is text to read on top. */
  dim: boolean;
}

/** Movement this slow looks the same at 30 frames a second, for half the battery. */
const FRAME_MS = 1000 / 30;
/** Soft scenes are drawn small and stretched, which nobody can see. */
const SHARPNESS: Record<Scene, number> = { aurora: 0.4, waves: 1.5, stars: 1.5 };

export function Background({ scene, dim }: BackgroundProps) {
  const ref = useRef<HTMLCanvasElement>(null);
  const still = useMediaQuery("(prefers-reduced-motion: reduce)");
  // Read by every frame, so a change glides in rather than starting over.
  const wanted = useRef({ scene, dim, still });
  wanted.current = { scene, dim, still };
  const redraw = useRef(() => {});

  useEffect(() => {
    const canvas = ref.current!;
    let stop = start(canvas, wanted, redraw);
    const onLost = (event: Event) => {
      event.preventDefault();
      stop();
    };
    const onRestored = () => {
      stop = start(canvas, wanted, redraw);
    };
    canvas.addEventListener("webglcontextlost", onLost);
    canvas.addEventListener("webglcontextrestored", onRestored);
    return () => {
      stop();
      canvas.removeEventListener("webglcontextlost", onLost);
      canvas.removeEventListener("webglcontextrestored", onRestored);
    };
  }, []);

  useEffect(() => redraw.current(), [scene, dim, still]);

  return <canvas ref={ref} className="background" aria-hidden="true" />;
}

type Ref<T> = { current: T };

function start(canvas: HTMLCanvasElement, wanted: Ref<{ scene: Scene; dim: boolean; still: boolean }>, redraw: Ref<() => void>) {
  const gl = canvas.getContext("webgl", { alpha: false, antialias: false, depth: false, powerPreference: "low-power" });
  const program = gl && build(gl);
  // Without WebGL the page keeps its plain background.
  canvas.hidden = !program;
  if (!gl || !program) return () => {};

  gl.useProgram(program);
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
  gl.enableVertexAttribArray(0);
  gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
  const uniform = Object.fromEntries(
    ["size", "time", "scene", "strength", "light", "density"].map((name) => [name, gl.getUniformLocation(program, name)]),
  );

  const root = document.documentElement;
  const isLight = () => (root.dataset.theme === "light" ? 1 : 0);
  const strengthFor = (dim: boolean) => (dim ? 0.45 : 1);

  let time = 40 + Math.random() * 400;
  let strength = strengthFor(wanted.current.dim);
  let last = performance.now();
  let frame = 0;

  const draw = () => {
    const { scene } = wanted.current;
    const { clientWidth: width, clientHeight: height } = canvas;
    if (!width || !height) return;
    const density = Math.min(SHARPNESS[scene], devicePixelRatio);
    const w = Math.max(1, Math.round(width * density));
    const h = Math.max(1, Math.round(height * density));
    if (canvas.width !== w || canvas.height !== h) {
      canvas.width = w;
      canvas.height = h;
      gl.viewport(0, 0, w, h);
    }
    gl.uniform2f(uniform.size!, width, height);
    gl.uniform1f(uniform.time!, time);
    gl.uniform1f(uniform.scene!, SCENES.indexOf(scene));
    gl.uniform1f(uniform.strength!, strength);
    gl.uniform1f(uniform.light!, isLight());
    gl.uniform1f(uniform.density!, density);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  };

  const tick = (now: number) => {
    frame = requestAnimationFrame(tick);
    const passed = now - last;
    if (passed < FRAME_MS - 2) return;
    last = now;
    // Capped, so coming back after a pause carries on instead of jumping.
    const seconds = Math.min(passed, 100) / 1000;
    time += seconds;
    strength += (strengthFor(wanted.current.dim) - strength) * Math.min(1, seconds * 1.5);
    draw();
  };

  const refresh = () => {
    cancelAnimationFrame(frame);
    if (document.hidden) return;
    if (wanted.current.still) {
      strength = strengthFor(wanted.current.dim);
      draw();
    } else {
      frame = requestAnimationFrame(tick);
    }
  };

  redraw.current = refresh;
  const resized = new ResizeObserver(() => {
    // Resizing clears the canvas, so draw now rather than flash until the next frame.
    if (!document.hidden) draw();
  });
  const rethemed = new MutationObserver(refresh);
  resized.observe(canvas);
  rethemed.observe(root, { attributeFilter: ["data-theme"] });
  document.addEventListener("visibilitychange", refresh);
  refresh();

  return () => {
    cancelAnimationFrame(frame);
    redraw.current = () => {};
    resized.disconnect();
    rethemed.disconnect();
    document.removeEventListener("visibilitychange", refresh);
  };
}

function build(gl: WebGLRenderingContext) {
  const program = gl.createProgram();
  for (const [type, source] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, FRAGMENT]] as const) {
    const shader = gl.createShader(type);
    if (!shader) return null;
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    gl.attachShader(program, shader);
  }
  gl.bindAttribLocation(program, 0, "corner");
  gl.linkProgram(program);
  return gl.getProgramParameter(program, gl.LINK_STATUS) ? program : null;
}
