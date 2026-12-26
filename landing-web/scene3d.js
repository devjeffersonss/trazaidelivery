// TrazAi Studio 3D Product Render — Procedural Thermal Delivery Backpack (Three.js)
// Clean industrial-design studio lighting on neutral surface (no neon/sci-fi artifacts).
// Supports smooth 360-degree pointer drag inspection with damped inertia.

import * as THREE from 'https://cdn.jsdelivr.net/npm/three@0.170.0/build/three.module.js';

export function initStudioBag3D(canvas) {
  if (!canvas) return null;

  const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  const renderer = new THREE.WebGLRenderer({
    canvas,
    antialias: true,
    alpha: true,
    powerPreference: 'high-performance',
  });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.08;

  const scene = new THREE.Scene();

  const camera = new THREE.PerspectiveCamera(32, 1, 0.1, 100);
  camera.position.set(0, 1.1, 6.2);
  camera.lookAt(0, 0.05, 0);

  // ============================================================
  // Clean Product-Photography Studio Lighting (Softbox 3-Point)
  // ============================================================
  const hemiLight = new THREE.HemisphereLight(0xffffff, 0xe2e8f0, 1.15);
  scene.add(hemiLight);

  const keySoftbox = new THREE.DirectionalLight(0xfffaf5, 1.85);
  keySoftbox.position.set(4.5, 6.5, 5.0);
  keySoftbox.castShadow = true;
  keySoftbox.shadow.mapSize.width = 1024;
  keySoftbox.shadow.mapSize.height = 1024;
  keySoftbox.shadow.camera.near = 1;
  keySoftbox.shadow.camera.far = 20;
  keySoftbox.shadow.bias = -0.0008;
  keySoftbox.shadow.normalBias = 0.025;
  scene.add(keySoftbox);

  const fillSoftbox = new THREE.DirectionalLight(0xf1f5f9, 0.85);
  fillSoftbox.position.set(-5.0, 3.0, 3.5);
  scene.add(fillSoftbox);

  const rimLight = new THREE.DirectionalLight(0xffffff, 0.65);
  rimLight.position.set(-1.5, 4.5, -5.0);
  scene.add(rimLight);

  // Soft Studio Ground Shadow Receiver
  const floor = new THREE.Mesh(
    new THREE.PlaneGeometry(16, 16),
    new THREE.ShadowMaterial({ opacity: 0.14 }),
  );
  floor.rotation.x = -Math.PI / 2;
  floor.position.y = -1.1;
  floor.receiveShadow = true;
  scene.add(floor);

  // ============================================================
  // Helper: Exact-Dimension Rounded Box (Zero Coplanar Z-Fighting)
  // ============================================================
  function createRoundedBox(w, h, d, r = 0.12) {
    const bw = Math.max(w - r * 2, 0.01);
    const bh = Math.max(h - r * 2, 0.01);
    const bd = Math.max(d - r * 2, 0.01);
    const corner = Math.min(r * 0.55, bw * 0.45, bh * 0.45);
    const shape = new THREE.Shape();
    const x = -bw / 2;
    const y = -bh / 2;
    shape.moveTo(x + corner, y);
    shape.lineTo(x + bw - corner, y);
    shape.quadraticCurveTo(x + bw, y, x + bw, y + corner);
    shape.lineTo(x + bw, y + bh - corner);
    shape.quadraticCurveTo(x + bw, y + bh, x + bw - corner, y + bh);
    shape.lineTo(x + corner, y + bh);
    shape.quadraticCurveTo(x, y + bh, x, y + bh - corner);
    shape.lineTo(x, y + corner);
    shape.quadraticCurveTo(x, y, x + corner, y);

    const geo = new THREE.ExtrudeGeometry(shape, {
      depth: bd,
      bevelEnabled: true,
      bevelSegments: 5,
      steps: 1,
      bevelSize: r,
      bevelThickness: r,
    });
    geo.center();
    return geo;
  }

  // ============================================================
  // Procedural Materials (Matte Cordura, Thermal Vinyl, Brushed Aluminum)
  // ============================================================
  const crimsonMatte = new THREE.MeshStandardMaterial({
    color: 0xd91c2b,
    roughness: 0.58,
    metalness: 0.04,
  });

  const charcoalFabric = new THREE.MeshStandardMaterial({
    color: 0x181c24,
    roughness: 0.72,
    metalness: 0.06,
  });

  const rubberBaseMat = new THREE.MeshStandardMaterial({
    color: 0x111318,
    roughness: 0.85,
    metalness: 0.02,
  });

  const reflectiveStripMat = new THREE.MeshStandardMaterial({
    color: 0xe5e7eb,
    roughness: 0.24,
    metalness: 0.78,
  });

  const zipperMat = new THREE.MeshStandardMaterial({
    color: 0x2a2f3a,
    roughness: 0.35,
    metalness: 0.65,
  });

  const badgeWhiteMat = new THREE.MeshStandardMaterial({
    color: 0xffffff,
    roughness: 0.32,
    metalness: 0.05,
  });

  // ============================================================
  // Thermal Delivery Backpack Assembly (Clean Non-Overlapping Clearance)
  // ============================================================
  const bag = new THREE.Group();
  bag.position.y = 0.0;
  scene.add(bag);

  // Main Insulated Thermal Body: exact outer (1.86 x 1.92 x 1.54)
  const mainBody = new THREE.Mesh(
    createRoundedBox(1.86, 1.92, 1.54, 0.12),
    crimsonMatte,
  );
  mainBody.castShadow = true;
  mainBody.receiveShadow = true;
  bag.add(mainBody);

  // Reinforced Top Lid Shell: +0.05 overhang on all sides (1.96 x 0.34 x 1.64)
  const topLid = new THREE.Mesh(
    createRoundedBox(1.96, 0.34, 1.64, 0.09),
    charcoalFabric,
  );
  topLid.position.y = 0.94;
  topLid.castShadow = true;
  bag.add(topLid);

  // Zipper Trim Seam tucked cleanly below topLid
  const zipperTrack = new THREE.Mesh(
    createRoundedBox(1.92, 0.055, 1.60, 0.015),
    zipperMat,
  );
  zipperTrack.position.y = 0.755;
  bag.add(zipperTrack);

  // Heavy-Duty Waterproof Rubber Base: +0.05 wider on all sides (1.96 x 0.28 x 1.64)
  const bottomBase = new THREE.Mesh(
    createRoundedBox(1.96, 0.28, 1.64, 0.085),
    rubberBaseMat,
  );
  bottomBase.position.y = -0.92;
  bottomBase.castShadow = true;
  bag.add(bottomBase);

  // Front Insulated Receipt / Menu Pocket Panel (clear gap below brand plaque)
  const frontPocket = new THREE.Mesh(
    createRoundedBox(1.48, 0.80, 0.12, 0.04),
    charcoalFabric,
  );
  frontPocket.position.set(0, -0.26, 0.80);
  frontPocket.castShadow = true;
  bag.add(frontPocket);

  // Safety Reflective Band on Front Pocket
  const frontReflector = new THREE.Mesh(
    new THREE.BoxGeometry(1.34, 0.075, 0.025),
    reflectiveStripMat,
  );
  frontReflector.position.set(0, -0.54, 0.866);
  bag.add(frontReflector);

  // Side Drink Holder Pockets & Reflective Strips (proud of mainBody ±0.93)
  [-1, 1].forEach((dir) => {
    const sidePocket = new THREE.Mesh(
      createRoundedBox(0.10, 0.84, 1.12, 0.035),
      charcoalFabric,
    );
    sidePocket.position.set(dir * 0.95, -0.18, 0);
    sidePocket.castShadow = true;
    bag.add(sidePocket);

    const sideReflector = new THREE.Mesh(
      new THREE.BoxGeometry(0.025, 0.075, 0.98),
      reflectiveStripMat,
    );
    sideReflector.position.set(dir * 1.006, -0.46, 0);
    bag.add(sideReflector);
  });

  // Official TrazAi Brand Plaque on Upper Front (clean margin above frontPocket)
  const emblemPlaque = new THREE.Mesh(
    createRoundedBox(1.18, 0.36, 0.05, 0.02),
    badgeWhiteMat,
  );
  emblemPlaque.position.set(0, 0.45, 0.788);
  bag.add(emblemPlaque);

  const logoLoader = new THREE.TextureLoader();
  logoLoader.load('./assets/TrazAi.svg', (tex) => {
    tex.colorSpace = THREE.SRGBColorSpace;
    tex.anisotropy = Math.min(renderer.capabilities.getMaxAnisotropy(), 8);
    const logoMat = new THREE.MeshBasicMaterial({
      map: tex,
      transparent: true,
    });
    const logoPlane = new THREE.Mesh(
      new THREE.PlaneGeometry(0.96, 0.26),
      logoMat,
    );
    logoPlane.position.set(0, 0.45, 0.818);
    bag.add(logoPlane);
    renderer.render(scene, camera);
  });

  // Top Grab Handle
  const handleGeo = new THREE.TorusGeometry(0.28, 0.045, 16, 32, Math.PI);
  const handle = new THREE.Mesh(handleGeo, charcoalFabric);
  handle.position.set(0, 1.09, 0);
  handle.castShadow = true;
  bag.add(handle);

  // Back Ergonomic Padded Shoulder Straps
  [-0.46, 0.46].forEach((sx) => {
    const strap = new THREE.Mesh(
      createRoundedBox(0.24, 1.48, 0.14, 0.04),
      charcoalFabric,
    );
    strap.position.set(sx, 0.02, -0.82);
    strap.castShadow = true;
    bag.add(strap);
  });

  // Back Lumbar Cushion
  const backPad = new THREE.Mesh(
    createRoundedBox(1.38, 0.54, 0.10, 0.04),
    rubberBaseMat,
  );
  backPad.position.set(0, -0.42, -0.79);
  bag.add(backPad);

  // Initial Product Photography Angle (Three-Quarter View)
  let targetRotY = -0.52;
  let currentRotY = -0.52;
  let targetRotX = 0.08;
  let currentRotX = 0.08;
  let isDragging = false;
  let lastX = 0;
  let lastY = 0;
  let isVisible = true;
  let rafId = null;

  // Interactive 360 Drag Controls
  canvas.style.cursor = 'grab';

  canvas.addEventListener('pointerdown', (e) => {
    isDragging = true;
    lastX = e.clientX;
    lastY = e.clientY;
    canvas.style.cursor = 'grabbing';
    canvas.setPointerCapture?.(e.pointerId);
  });

  window.addEventListener(
    'pointermove',
    (e) => {
      if (!isDragging) return;
      const dx = e.clientX - lastX;
      const dy = e.clientY - lastY;
      lastX = e.clientX;
      lastY = e.clientY;
      targetRotY += dx * 0.01;
      targetRotX = Math.max(-0.35, Math.min(0.42, targetRotX + dy * 0.006));
    },
    { passive: true },
  );

  window.addEventListener('pointerup', () => {
    if (!isDragging) return;
    isDragging = false;
    canvas.style.cursor = 'grab';
  });

  function resize() {
    const parent = canvas.parentElement;
    if (!parent) return;
    const w = Math.max(parent.clientWidth, 260);
    const h = Math.max(parent.clientHeight, 320);
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
  }
  resize();
  window.addEventListener('resize', resize);

  const observer = new IntersectionObserver(
    (entries) => {
      isVisible = entries[0]?.isIntersecting ?? true;
    },
    { threshold: 0.05 },
  );
  observer.observe(canvas);

  const clock = new THREE.Clock();

  function animate() {
    rafId = requestAnimationFrame(animate);
    if (!isVisible) return;

    const dt = Math.min(clock.getDelta(), 0.05);
    if (!isDragging && !reducedMotion) {
      targetRotY += dt * 0.24;
    }

    currentRotY += (targetRotY - currentRotY) * 0.1;
    currentRotX += (targetRotX - currentRotX) * 0.1;

    bag.rotation.y = currentRotY;
    bag.rotation.x = currentRotX;

    renderer.render(scene, camera);
  }
  animate();

  return {
    setAccentColor(hex) {
      crimsonMatte.color.setHex(hex);
    },
    destroy() {
      if (rafId) cancelAnimationFrame(rafId);
      observer.disconnect();
      window.removeEventListener('resize', resize);
      renderer.dispose();
    },
  };
}
