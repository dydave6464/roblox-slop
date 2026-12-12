// One 3D view, created the first time it is needed and reused for every robot.
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';

export function createViewer(holder) {
  const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true });
  renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
  const canvas = renderer.domElement;
  canvas.tabIndex = 0;
  canvas.setAttribute('role', 'img');
  holder.append(canvas);

  const scene = new THREE.Scene();
  const environment = new THREE.PMREMGenerator(renderer);
  const room = new RoomEnvironment();
  scene.environment = environment.fromScene(room, 0.04).texture;
  room.dispose();
  environment.dispose();
  const sun = new THREE.DirectionalLight(0xffffff, 1.5);
  sun.position.set(3, 5, 4);
  scene.add(sun);

  const camera = new THREE.PerspectiveCamera(40, 1, 0.1, 100);
  const controls = new OrbitControls(camera, canvas);
  controls.enablePan = false;
  controls.autoRotateSpeed = 2.5;

  const loader = new GLTFLoader();
  let model = null;
  let request = 0;
  let mixer = null;          // plays the robot's movement
  let isLand = false;        // a wide, flat plot rather than a robot

  function dispose(root) {
    root.traverse((node) => {
      node.geometry?.dispose();
      for (const material of [node.material].flat()) {
        if (!material) continue;
        for (const value of Object.values(material)) if (value?.isTexture) value.dispose();
        material.dispose();
      }
    });
  }

  function clear() {
    request += 1;
    if (model) {
      scene.remove(model);
      dispose(model);
      model = null;
    }
  }

  function resetView() {
    if (!model) return;
    resize();
    const box = new THREE.Box3().setFromObject(model);
    const sphere = box.getBoundingSphere(new THREE.Sphere());
    const radius = sphere.radius || 1;
    // Land is flat, so in a wide window it can be closer than a tall model.
    const halfAngle = Math.atan(Math.tan(THREE.MathUtils.degToRad(camera.fov / 2)) * Math.min(isLand ? 1.12 : 1, camera.aspect));
    const distance = (radius / Math.sin(halfAngle)) * 1.05;
    camera.near = distance / 1000;
    camera.far = distance * 10;
    camera.updateProjectionMatrix();
    // Land is looked down on, can be zoomed into closely, and is never seen from underneath.
    controls.minDistance = radius * (isLand ? 0.25 : 1.1);
    controls.maxPolarAngle = isLand ? Math.PI * 0.48 : Math.PI;
    controls.maxDistance = distance * 4;
    controls.target.copy(sphere.center);
    camera.position.copy(sphere.center).add(new THREE.Vector3(0.6, isLand ? 0.75 : 0.3, 1).setLength(distance));
    controls.update();
  }

  // Resolves to false if a newer request replaced this one.
  async function load(url, { keepView = false, land = false } = {}) {
    const mine = ++request;
    const gltf = await loader.loadAsync(url);
    if (new THREE.Box3().setFromObject(gltf.scene).isEmpty()) throw new Error('The model is empty');
    if (mine !== request) {
      dispose(gltf.scene);
      return false;
    }
    const hadModel = Boolean(model);
    if (model) {
      scene.remove(model);
      dispose(model);
    }
    model = gltf.scene;
    mixer = gltf.animations.length && !matchMedia('(prefers-reduced-motion: reduce)').matches ? new THREE.AnimationMixer(model) : null;
    mixer?.clipAction(gltf.animations[0]).play();
    isLand = land;
    scene.add(model);
    resize();
    if (!keepView || !hadModel) resetView();
    return true;
  }

  function resize() {
    const { clientWidth: width, clientHeight: height } = holder;
    if (!width || !height) return;
    renderer.setSize(width, height, false);
    camera.aspect = width / height;
    camera.updateProjectionMatrix();
  }
  new ResizeObserver(resize).observe(holder);

  const turn = new THREE.Spherical();
  const offset = new THREE.Vector3();
  canvas.addEventListener('keydown', (event) => {
    if (event.ctrlKey || event.metaKey || event.altKey) return;
    turn.setFromVector3(offset.copy(camera.position).sub(controls.target));
    switch (event.key) {
      case 'ArrowLeft': turn.theta -= 0.15; break;
      case 'ArrowRight': turn.theta += 0.15; break;
      case 'ArrowUp': turn.phi -= 0.15; break;
      case 'ArrowDown': turn.phi += 0.15; break;
      case '+': case '=': turn.radius *= 0.9; break;
      case '-': turn.radius /= 0.9; break;
      default: return;
    }
    event.preventDefault();
    turn.radius = THREE.MathUtils.clamp(turn.radius, controls.minDistance, controls.maxDistance);
    camera.position.setFromSpherical(turn.makeSafe()).add(controls.target);
    controls.update();
  });

  const timer = new THREE.Clock();
  return {
    load,
    clear,
    resetView,
    setLabel: (text) => canvas.setAttribute('aria-label', text),
    setSpin: (on) => { controls.autoRotate = on; },
    start: () => {
      timer.getDelta();
      renderer.setAnimationLoop(() => {
        const dt = timer.getDelta();
        mixer?.update(dt);
        controls.update(dt);
        renderer.render(scene, camera);
      });
    },
    stop: () => renderer.setAnimationLoop(null),
  };
}
