import * as THREE from 'https://cdn.jsdelivr.net/npm/three@0.170.0/build/three.module.js';

/**
 * Procedural 3D SaborJá Delivery Centerpiece (img2threejs principles):
 * - Macro -> Meso -> Micro articulated hierarchy (chassis, thermal bag, wheels, handlebars, headlight, floating GPS pin)
 * - Calibrated PBR MeshStandardMaterial / MeshPhysicalMaterial finishes
 * - Three-point studio lighting (key, cool fill, crimson rim)
 * - GPU-friendly loop with automatic pause when hidden or prefers-reduced-motion
 */
export function mountDeliveryScene(container, { compact = false } = {}) {
  if (!container) return null;

  const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  const scene = new THREE.Scene();

  const width = Math.max(container.clientWidth || 360, 200);
  const height = Math.max(container.clientHeight || (compact ? 180 : 320), 140);

  const camera = new THREE.PerspectiveCamera(34, width / height, 0.1, 100);
  camera.position.set(compact ? 4.4 : 4.8, compact ? 2.5 : 2.8, compact ? 5.6 : 6.1);
  camera.lookAt(0, 0.75, 0);

  const renderer = new THREE.WebGLRenderer({
    antialias: true,
    alpha: true,
    powerPreference: 'high-performance',
  });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.setSize(width, height);
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.12;
  container.innerHTML = '';
  container.appendChild(renderer.domElement);

  // Studio Three-Point Lighting
  const ambient = new THREE.HemisphereLight(0xfff5f6, 0x1b1f2a, 0.9);
  scene.add(ambient);

  const keyLight = new THREE.DirectionalLight(0xffffff, 2.2);
  keyLight.position.set(5, 8, 6);
  scene.add(keyLight);

  const fillLight = new THREE.DirectionalLight(0x93c5fd, 0.85);
  fillLight.position.set(-6, 4, 3);
  scene.add(fillLight);

  const rimLight = new THREE.PointLight(0xea1d2c, 3.2, 14);
  rimLight.position.set(-2.2, 2.6, -3.4);
  scene.add(rimLight);

  // Shared PBR Materials
  const crimsonPaint = new THREE.MeshPhysicalMaterial({
    color: 0xea1d2c,
    roughness: 0.24,
    metalness: 0.18,
    clearcoat: 0.85,
    clearcoatRoughness: 0.15,
  });

  const deepCrimson = new THREE.MeshStandardMaterial({
    color: 0xb91c1c,
    roughness: 0.38,
    metalness: 0.15,
  });

  const matteSlate = new THREE.MeshStandardMaterial({
    color: 0x1e222b,
    roughness: 0.78,
    metalness: 0.12,
  });

  const chromeMetal = new THREE.MeshStandardMaterial({
    color: 0xe5e7eb,
    roughness: 0.18,
    metalness: 0.92,
  });

  const warmGlow = new THREE.MeshStandardMaterial({
    color: 0xfffbeb,
    emissive: 0xfef08a,
    emissiveIntensity: 1.8,
    roughness: 0.2,
  });

  const pearlWhite = new THREE.MeshStandardMaterial({
    color: 0xf8fafc,
    roughness: 0.35,
    metalness: 0.08,
  });

  const emeraldAccent = new THREE.MeshStandardMaterial({
    color: 0x22c55e,
    emissive: 0x16a34a,
    emissiveIntensity: 0.55,
    roughness: 0.3,
  });

  // Root pivot for smooth orbital float & mouse parallax
  const root = new THREE.Group();
  scene.add(root);

  // Soft stage disc pedestal
  const stageRing = new THREE.Mesh(
    new THREE.RingGeometry(1.45, 1.95, 64),
    new THREE.MeshBasicMaterial({
      color: 0xea1d2c,
      transparent: true,
      opacity: 0.18,
      side: THREE.DoubleSide,
    }),
  );
  stageRing.rotation.x = -Math.PI / 2;
  stageRing.position.y = 0.02;
  root.add(stageRing);

  const stageDisc = new THREE.Mesh(
    new THREE.CylinderGeometry(1.72, 1.85, 0.08, 48),
    new THREE.MeshStandardMaterial({
      color: 0x171a22,
      roughness: 0.55,
      metalness: 0.3,
    }),
  );
  stageDisc.position.y = -0.04;
  root.add(stageDisc);

  // Scooter Assembly
  const scooter = new THREE.Group();
  scooter.position.y = 0.06;
  root.add(scooter);

  function createWheel(xPos) {
    const wheelGroup = new THREE.Group();
    wheelGroup.position.set(xPos, 0.36, 0);

    const tire = new THREE.Mesh(
      new THREE.TorusGeometry(0.28, 0.1, 16, 32),
      matteSlate,
    );
    wheelGroup.add(tire);

    const rim = new THREE.Mesh(
      new THREE.CylinderGeometry(0.18, 0.18, 0.11, 24),
      chromeMetal,
    );
    rim.rotation.x = Math.PI / 2;
    wheelGroup.add(rim);

    const hub = new THREE.Mesh(
      new THREE.CylinderGeometry(0.06, 0.06, 0.14, 16),
      crimsonPaint,
    );
    hub.rotation.x = Math.PI / 2;
    wheelGroup.add(hub);

    return wheelGroup;
  }

  const rearWheel = createWheel(-0.78);
  const frontWheel = createWheel(0.86);
  scooter.add(rearWheel, frontWheel);

  // Deck / Footboard
  const deck = new THREE.Mesh(new THREE.BoxGeometry(1.18, 0.14, 0.52), matteSlate);
  deck.position.set(0.02, 0.36, 0);
  scooter.add(deck);

  // Rear Body Shell
  const rearBody = new THREE.Mesh(new THREE.BoxGeometry(0.92, 0.44, 0.56), crimsonPaint);
  rearBody.position.set(-0.56, 0.62, 0);
  scooter.add(rearBody);

  // Seat Cushion
  const seat = new THREE.Mesh(new THREE.BoxGeometry(0.68, 0.13, 0.46), matteSlate);
  seat.position.set(-0.32, 0.9, 0);
  scooter.add(seat);

  // Front Shield & Steering Column
  const frontShield = new THREE.Mesh(new THREE.BoxGeometry(0.26, 0.82, 0.48), crimsonPaint);
  frontShield.position.set(0.66, 0.78, 0);
  frontShield.rotation.z = 0.24;
  scooter.add(frontShield);

  const frontFender = new THREE.Mesh(
    new THREE.CylinderGeometry(0.32, 0.32, 0.24, 24, 1, false, 0, Math.PI),
    crimsonPaint,
  );
  frontFender.position.set(0.86, 0.42, 0);
  frontFender.rotation.z = -0.3;
  scooter.add(frontFender);

  // Steering Stem & Handlebars
  const stem = new THREE.Mesh(new THREE.CylinderGeometry(0.05, 0.06, 0.55, 14), chromeMetal);
  stem.position.set(0.58, 1.18, 0);
  stem.rotation.z = 0.24;
  scooter.add(stem);

  const handlebar = new THREE.Mesh(new THREE.CylinderGeometry(0.035, 0.035, 0.82, 14), chromeMetal);
  handlebar.position.set(0.52, 1.38, 0);
  handlebar.rotation.x = Math.PI / 2;
  scooter.add(handlebar);

  for (const side of [-0.36, 0.36]) {
    const grip = new THREE.Mesh(new THREE.CylinderGeometry(0.045, 0.045, 0.18, 12), matteSlate);
    grip.position.set(0.52, 1.38, side);
    grip.rotation.x = Math.PI / 2;
    scooter.add(grip);
  }

  // Headlight Housing & Glowing Lens
  const headlight = new THREE.Mesh(new THREE.CylinderGeometry(0.11, 0.13, 0.12, 20), chromeMetal);
  headlight.position.set(0.75, 1.15, 0);
  headlight.rotation.z = Math.PI / 2;
  scooter.add(headlight);

  const lens = new THREE.Mesh(new THREE.SphereGeometry(0.1, 16, 16), warmGlow);
  lens.position.set(0.81, 1.15, 0);
  lens.scale.set(0.45, 1, 1);
  scooter.add(lens);

  // Rear Thermal Delivery Box (Iconic iFood / SaborJá Bag)
  const bagGroup = new THREE.Group();
  bagGroup.position.set(-0.92, 1.24, 0);
  scooter.add(bagGroup);

  const bagBox = new THREE.Mesh(new THREE.BoxGeometry(0.72, 0.68, 0.66), crimsonPaint);
  bagGroup.add(bagBox);

  const bagLid = new THREE.Mesh(new THREE.BoxGeometry(0.76, 0.12, 0.7), deepCrimson);
  bagLid.position.y = 0.35;
  bagGroup.add(bagLid);

  // Reflective White Stripe + Live Green Status Pill on Bag
  const stripe = new THREE.Mesh(new THREE.BoxGeometry(0.74, 0.07, 0.68), pearlWhite);
  stripe.position.y = -0.14;
  bagGroup.add(stripe);

  const liveLed = new THREE.Mesh(new THREE.SphereGeometry(0.055, 14, 14), emeraldAccent);
  liveLed.position.set(0, 0.1, 0.34);
  bagGroup.add(liveLed);

  // Floating 3D Location Pin above the Scooter
  const pinGroup = new THREE.Group();
  pinGroup.position.set(0.05, 2.22, 0);
  root.add(pinGroup);

  const pinHead = new THREE.Mesh(new THREE.SphereGeometry(0.24, 24, 24), crimsonPaint);
  pinHead.position.y = 0.18;
  pinGroup.add(pinHead);

  const pinCone = new THREE.Mesh(new THREE.ConeGeometry(0.21, 0.42, 24), crimsonPaint);
  pinCone.rotation.x = Math.PI;
  pinCone.position.y = -0.08;
  pinGroup.add(pinCone);

  const pinCenter = new THREE.Mesh(new THREE.SphereGeometry(0.1, 18, 18), pearlWhite);
  pinCenter.position.set(0, 0.18, 0.18);
  pinGroup.add(pinCenter);

  // Subtle orbiting micro-particles (ambient layer)
  const particleGroup = new THREE.Group();
  root.add(particleGroup);
  const dotGeo = new THREE.SphereGeometry(0.035, 10, 10);
  for (let i = 0; i < 6; i++) {
    const angle = (i / 6) * Math.PI * 2;
    const dot = new THREE.Mesh(dotGeo, i % 2 === 0 ? emeraldAccent : pearlWhite);
    dot.position.set(Math.cos(angle) * 1.65, 0.5 + (i % 3) * 0.45, Math.sin(angle) * 1.65);
    particleGroup.add(dot);
  }

  // Interactive Pointer Parallax (using GSAP quickTo if available)
  const target = { rotY: -0.45, rotX: 0.06 };
  const hasGsap = typeof window.gsap !== 'undefined';
  const rotYTo = hasGsap ? window.gsap.quickTo(target, 'rotY', { duration: 0.55, ease: 'power3.out' }) : null;
  const rotXTo = hasGsap ? window.gsap.quickTo(target, 'rotX', { duration: 0.55, ease: 'power3.out' }) : null;

  function onPointerMove(e) {
    if (reduceMotion) return;
    const rect = container.getBoundingClientRect();
    const nx = ((e.clientX - rect.left) / Math.max(rect.width, 1)) * 2 - 1;
    const ny = ((e.clientY - rect.top) / Math.max(rect.height, 1)) * 2 - 1;
    if (rotYTo && rotXTo) {
      rotYTo(-0.45 + nx * 0.42);
      rotXTo(0.06 + ny * 0.14);
    } else {
      target.rotY = -0.45 + nx * 0.42;
      target.rotX = 0.06 + ny * 0.14;
    }
  }

  function onPointerLeave() {
    if (rotYTo && rotXTo) {
      rotYTo(-0.45);
      rotXTo(0.06);
    }
  }

  container.addEventListener('pointermove', onPointerMove);
  container.addEventListener('pointerleave', onPointerLeave);

  // Resize observer
  const resizeObserver = new ResizeObserver(() => {
    const w = Math.max(container.clientWidth || 300, 180);
    const h = Math.max(container.clientHeight || 180, 140);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
    renderer.setSize(w, h);
  });
  resizeObserver.observe(container);

  // Animation loop with visibility & reduced-motion awareness
  let rafId = 0;
  let elapsed = 0;
  let lastTs = performance.now();

  function renderFrame(now) {
    const dt = Math.min((now - lastTs) / 1000, 0.05);
    lastTs = now;

    if (!document.hidden && container.offsetParent !== null) {
      if (!reduceMotion) {
        elapsed += dt;
        root.rotation.y = target.rotY + Math.sin(elapsed * 0.55) * 0.16;
        root.rotation.x = target.rotX;
        scooter.position.y = 0.06 + Math.sin(elapsed * 2.1) * 0.03;
        rearWheel.rotation.z -= dt * 2.2;
        frontWheel.rotation.z -= dt * 2.2;
        pinGroup.position.y = 2.22 + Math.sin(elapsed * 2.6) * 0.09;
        pinGroup.rotation.y = elapsed * 0.9;
        particleGroup.rotation.y = -elapsed * 0.25;
      } else {
        root.rotation.y = -0.45;
        root.rotation.x = 0.06;
      }
      renderer.render(scene, camera);
    }

    if (!reduceMotion) {
      rafId = requestAnimationFrame(renderFrame);
    }
  }

  renderer.render(scene, camera);
  if (!reduceMotion) {
    rafId = requestAnimationFrame(renderFrame);
  }

  return {
    destroy() {
      cancelAnimationFrame(rafId);
      resizeObserver.disconnect();
      container.removeEventListener('pointermove', onPointerMove);
      container.removeEventListener('pointerleave', onPointerLeave);
      renderer.dispose();
    },
  };
}
