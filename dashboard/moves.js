// The Movement and Guards pages: many robots moving at once on one 3D view.
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';

const SIZES = { step: 15, tile: 12.5, row: 20, tall: 10, columns: 6, player: 0 };

// A grey figure as tall as a player, to show how big things are
function player(height) {
  const material = new THREE.MeshStandardMaterial({ color: '#8792a2', roughness: 0.8 });
  const group = new THREE.Group();
  const body = new THREE.Mesh(new THREE.CapsuleGeometry(height * 0.15, height * 0.45, 4, 12), material);
  body.position.y = height * 0.375;
  const head = new THREE.Mesh(new THREE.SphereGeometry(height * 0.13, 16, 12), material);
  head.position.y = height * 0.87;
  group.add(body, head);
  return group;
}

function stripes(TILE) {
  const c = document.createElement('canvas');
  c.width = c.height = 64;
  const g = c.getContext('2d');
  g.fillStyle = '#dbe3ee'; g.fillRect(0, 0, 64, 64);
  g.fillStyle = '#c3cfdf'; g.fillRect(0, 0, 32, 32); g.fillRect(32, 32, 32, 32);
  const texture = new THREE.CanvasTexture(c);
  texture.wrapS = texture.wrapT = THREE.RepeatWrapping;
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.repeat.set(TILE / 5, TILE / 5);
  return texture;
}

function label(text, size) {
  const c = document.createElement('canvas');
  c.width = 512; c.height = 96;
  const g = c.getContext('2d');
  g.font = '700 50px system-ui, sans-serif';
  g.textAlign = 'center'; g.textBaseline = 'middle';
  g.fillStyle = '#16202f'; g.fillText(text, 256, 50);
  const map = new THREE.CanvasTexture(c);
  map.colorSpace = THREE.SRGBColorSpace;
  const mesh = new THREE.Mesh(new THREE.PlaneGeometry(size, size * 96 / 512), new THREE.MeshBasicMaterial({ map, transparent: true }));
  mesh.rotation.x = -Math.PI / 2.6;
  return mesh;
}

// show() takes robots: [{ id, name, kind, url, caption }], in the order of the rows
export function createMoves(holder, sizes = {}) {
  const { step: STEP, tile: TILE, row: ROW, tall: TALL, columns: COLUMNS, player: PLAYER } = { ...SIZES, ...sizes };
  const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true });
  renderer.setPixelRatio(Math.min(devicePixelRatio, 1.5));
  const canvas = renderer.domElement;
  canvas.setAttribute('role', 'img');
  canvas.setAttribute('aria-label', '3D view of moving robots');
  holder.append(canvas);
  const scene = new THREE.Scene();
  const environment = new THREE.PMREMGenerator(renderer);
  scene.environment = environment.fromScene(new RoomEnvironment(), 0.04).texture;
  const sun = new THREE.DirectionalLight(0xffffff, 1.5);
  sun.position.set(3, 6, 5);
  scene.add(sun);
  const camera = new THREE.PerspectiveCamera(35, 1, 1, 1000);
  const controls = new OrbitControls(camera, canvas);
  controls.maxPolarAngle = Math.PI * 0.49;
  const loader = new GLTFLoader();
  let actors = [];
  let round = 0;
  let playing = true;
  let speed = 1;
  let focused = 'All';

  // Puts the chosen robots together and moves the camera as close as still shows them all.
  function focus(kind) {
    focused = kind;
    const seen = actors.filter((a) => kind === 'All' || a.kind === kind).sort((a, b) => a.order - b.order);
    for (const a of actors) a.group.visible = seen.includes(a);
    if (!seen.length) return;
    const perRow = kind === 'All' ? COLUMNS : 3;
    const rows = Math.ceil(seen.length / perRow);
    const corners = [];
    seen.forEach(({ group }, n) => {
      const row = Math.floor(n / perRow);
      const inRow = Math.min(perRow, seen.length - row * perRow);
      group.position.set((n % perRow - (inRow - 1) / 2) * STEP, 0, (row - (rows - 1) / 2) * ROW);
      for (const x of [-TILE / 2, TILE / 2]) for (const [y, z] of [[0, -TILE / 2], [0, TILE / 2 + 2.5], [TALL, 0]]) corners.push(group.position.clone().add(new THREE.Vector3(x, y, z)));
    });
    const direction = new THREE.Vector3(kind === 'All' ? 0 : 0.45, kind === 'All' ? 0.6 : 0.4, 1).normalize();
    controls.target.set(0, TALL * 0.3, 0);
    let near = 10, far = 600;
    for (let n = 0; n < 20; n++) {
      const middle = (near + far) / 2;
      camera.position.copy(controls.target).addScaledVector(direction, middle);
      camera.lookAt(controls.target);
      camera.updateMatrixWorld();
      const fits = corners.every((corner) => {
        const q = corner.clone().project(camera);
        return Math.abs(q.x) < 0.97 && Math.abs(q.y) < 0.97 && q.z < 1;
      });
      if (fits) far = middle; else near = middle;
    }
    camera.position.copy(controls.target).addScaledVector(direction, far);
    controls.update();
  }

  function resize() {
    const { clientWidth: w, clientHeight: h } = holder;
    if (!w || !h) return;
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
  }
  new ResizeObserver(() => { resize(); focus(focused); }).observe(holder);

  async function show(robots) {
    const mine = ++round;
    for (const actor of actors) scene.remove(actor.group);
    actors = [];
    const failed = [];
    await Promise.all(robots.map(async (robot, order) => {
      const group = new THREE.Group();
      try {
        const gltf = await loader.loadAsync(robot.url);
        if (mine !== round) return;
        const floor = stripes(TILE);
        const tile = new THREE.Mesh(new THREE.PlaneGeometry(TILE, TILE), new THREE.MeshBasicMaterial({ map: floor }));
        tile.rotation.x = -Math.PI / 2;
        const name = label(robot.caption ?? `${robot.name} · ${robot.kind}`, TILE * 0.96);
        name.position.set(0, 0.6, TILE / 2 + 1.3);
        group.add(tile, gltf.scene, name);
        if (PLAYER) {
          const figure = player(PLAYER);
          figure.position.set(-TILE * 0.42, 0, TILE * 0.42);
          group.add(figure);
        }
        const mixer = new THREE.AnimationMixer(gltf.scene);
        const clip = gltf.animations[0];
        if (clip) mixer.clipAction(clip).play();
        let go = [0, 0];
        gltf.scene.traverse((node) => { if (node.userData.go) go = node.userData.go; });
        scene.add(group);
        actors.push({ kind: robot.kind, order, group, mixer, floor, vx: -go[0] / clip.duration, vz: go[1] / clip.duration });
      } catch (error) {
        console.error(robot.id, error);
        failed.push(robot.name);
      }
    }));
    if (mine === round) focus(focused);
    return failed;
  }

  const clock = new THREE.Clock();
  return {
    show, focus,
    setPlaying: (on) => { playing = on; },
    setSpeed: (x) => { speed = x; },
    start() {
      clock.getDelta();
      resize();
      renderer.setAnimationLoop(() => {
        const dt = Math.min(clock.getDelta(), 0.1) * (playing ? speed : 0);
        for (const { mixer, floor, vx, vz } of actors) {
          mixer.update(dt);
          // The floor slides backwards under the robot
          floor.offset.x = (floor.offset.x + vx * dt / 5) % 1;
          floor.offset.y = (floor.offset.y - vz * dt / 5) % 1;
        }
        controls.update();
        renderer.render(scene, camera);
      });
    },
    stop: () => renderer.setAnimationLoop(null),
  };
}
