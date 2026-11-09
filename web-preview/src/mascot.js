//
//  mascot.js - Nâng cấp PBR cao cấp, biểu cảm, head tracking, particles
//  AR Hand Interaction Web Preview
//

import * as THREE from 'three';

export class MascotDroid {
  constructor() {
    this.root = new THREE.Group();
    this.currentState = 'idle';

    // Cấu trúc phân cấp các khớp
    this.bodyContainer = new THREE.Group();
    this.headNode = new THREE.Group();
    this.headPitchNode = new THREE.Group(); // Quay gật lên xuống
    this.torsoNode = new THREE.Group();
    this.leftArmNode = new THREE.Group();
    this.rightArmNode = new THREE.Group();
    this.leftLegNode = new THREE.Group();
    this.rightLegNode = new THREE.Group();

    // Mắt LED & Ngực phát sáng
    this.leftEye = null;
    this.rightEye = null;
    this.chestBadge = null;

    // Contact Shadow & Selection Ring
    this.contactShadowNode = null;
    this.selectionRingNode = null;
    this.shadowCatcherNode = null;

    // Hệ thống Hạt Triệu Hồi (Summon Particles)
    this.particleSystem = null;
    this.isSummoning = false;
    this.summonProgress = 0;

    // Hiệu ứng vật lý nhấc bổng & tiếp đất
    this.elevationY = 0;
    this.targetElevationY = 0;
    this.verticalVelocity = 0;
    this.isHeld = false;

    // Head Tracking (Nhìn theo bàn tay)
    this.targetHeadYaw = 0;
    this.targetHeadPitch = 0;
    this.currentHeadYaw = 0;
    this.currentHeadPitch = 0;

    // Phản ứng khi chạm (Poke Reaction)
    this.isReactingToTouch = false;
    this.touchReactionTime = 0;

    // Trạng thái Animation
    this.animTime = 0;
    this.isJumping = false;
    this.jumpProgress = 0;
    this.isWaving = false;
    this.waveProgress = 0;

    // Tối ưu hóa Vector để tránh garbage collection
    this._tempVec = new THREE.Vector3();

    this.buildProceduralMascot();
    this.setupSelectionRing();
    this.setupContactShadow();
    this.setupSummonParticles();
  }

  buildProceduralMascot() {
    this.root.add(this.bodyContainer);

    // Bảng màu PBR cao cấp với hiệu ứng bề mặt bóng bẩy
    const primaryColor = 0x129be0;   // Cyan kim loại
    const secondaryColor = 0xf5f6fa; // Trắng ngọc trai
    const darkVisorColor = 0x141820; // Kính visor đen sâu
    const eyeGlowColor = 0x00ffcc;   // Xanh Neon phát sáng

    const primaryMat = new THREE.MeshStandardMaterial({
      color: primaryColor,
      roughness: 0.18,
      metalness: 0.45
    });

    const whiteMat = new THREE.MeshStandardMaterial({
      color: secondaryColor,
      roughness: 0.22,
      metalness: 0.15
    });

    const visorMat = new THREE.MeshStandardMaterial({
      color: darkVisorColor,
      roughness: 0.08,
      metalness: 0.85
    });

    const glowMat = new THREE.MeshBasicMaterial({
      color: eyeGlowColor
    });

    // 1. Chân (Legs)
    const legGeo = new THREE.CapsuleGeometry(0.12, 0.35, 12, 24);

    const leftLegMesh = new THREE.Mesh(legGeo, whiteMat);
    leftLegMesh.castShadow = true;
    leftLegMesh.position.y = -0.15;
    this.leftLegNode.position.set(-0.25, 0.35, 0);
    this.leftLegNode.add(leftLegMesh);
    this.bodyContainer.add(this.leftLegNode);

    const rightLegMesh = new THREE.Mesh(legGeo, whiteMat);
    rightLegMesh.castShadow = true;
    rightLegMesh.position.y = -0.15;
    this.rightLegNode.position.set(0.25, 0.35, 0);
    this.rightLegNode.add(rightLegMesh);
    this.bodyContainer.add(this.rightLegNode);

    // 2. Thân (Torso)
    const torsoGeo = new THREE.CapsuleGeometry(0.32, 0.65, 16, 24);
    const torsoMesh = new THREE.Mesh(torsoGeo, primaryMat);
    torsoMesh.castShadow = true;
    this.torsoNode.position.set(0, 0.75, 0);
    this.torsoNode.add(torsoMesh);
    this.bodyContainer.add(this.torsoNode);

    // Huy hiệu ngực
    const badgeGeo = new THREE.CylinderGeometry(0.12, 0.12, 0.04, 24);
    this.chestBadge = new THREE.Mesh(badgeGeo, glowMat);
    this.chestBadge.rotation.x = Math.PI / 2;
    this.chestBadge.position.set(0, 0.1, 0.33);
    this.torsoNode.add(this.chestBadge);

    // 3. Hai tay (Arms)
    const armGeo = new THREE.CapsuleGeometry(0.1, 0.45, 12, 24);

    const leftArmMesh = new THREE.Mesh(armGeo, whiteMat);
    leftArmMesh.castShadow = true;
    leftArmMesh.position.y = -0.22;
    this.leftArmNode.position.set(-0.48, 0.95, 0);
    this.leftArmNode.add(leftArmMesh);
    this.bodyContainer.add(this.leftArmNode);

    const rightArmMesh = new THREE.Mesh(armGeo, whiteMat);
    rightArmMesh.castShadow = true;
    rightArmMesh.position.y = -0.22;
    this.rightArmNode.position.set(0.48, 0.95, 0);
    this.rightArmNode.add(rightArmMesh);
    this.bodyContainer.add(this.rightArmNode);

    // 4. Đầu & Kính Visor (Có phân cấp Yaw và Pitch)
    this.headNode.position.set(0, 1.35, 0);
    this.headNode.add(this.headPitchNode);
    this.bodyContainer.add(this.headNode);

    const headGeo = new THREE.SphereGeometry(0.35, 32, 24);
    const headMesh = new THREE.Mesh(headGeo, whiteMat);
    headMesh.castShadow = true;
    this.headPitchNode.add(headMesh);

    // Visor
    const visorGeo = new THREE.SphereGeometry(0.32, 24, 24);
    const visorMesh = new THREE.Mesh(visorGeo, visorMat);
    visorMesh.scale.set(1.0, 0.65, 0.75);
    visorMesh.position.set(0, 0, 0.12);
    this.headPitchNode.add(visorMesh);

    // 2 Mắt LED
    const eyeGeo = new THREE.SphereGeometry(0.05, 16, 16);
    this.leftEye = new THREE.Mesh(eyeGeo, glowMat);
    this.leftEye.position.set(-0.12, 0.02, 0.34);
    this.headPitchNode.add(this.leftEye);

    this.rightEye = new THREE.Mesh(eyeGeo, glowMat);
    this.rightEye.position.set(0.12, 0.02, 0.34);
    this.headPitchNode.add(this.rightEye);

    // Ăng-ten
    const antennaBaseGeo = new THREE.CylinderGeometry(0.025, 0.025, 0.18, 12);
    const antennaBase = new THREE.Mesh(antennaBaseGeo, whiteMat);
    antennaBase.position.set(0, 0.42, 0);
    this.headPitchNode.add(antennaBase);

    const antennaTipGeo = new THREE.SphereGeometry(0.06, 16, 16);
    const antennaTip = new THREE.Mesh(antennaTipGeo, glowMat);
    antennaTip.position.set(0, 0.54, 0);
    this.headPitchNode.add(antennaTip);

    this.root.scale.set(0.85, 0.85, 0.85);
  }

  // Vòng chọn năng lượng Neon (Selection Ring)
  setupSelectionRing() {
    const ringGeo = new THREE.TorusGeometry(0.75, 0.028, 16, 64);
    const ringMat = new THREE.MeshBasicMaterial({
      color: 0x00ff88,
      transparent: true,
      opacity: 0.0
    });

    this.selectionRingNode = new THREE.Mesh(ringGeo, ringMat);
    this.selectionRingNode.rotation.x = Math.PI / 2;
    this.selectionRingNode.position.y = 0.01;
    this.root.add(this.selectionRingNode);
  }

  // Đĩa bóng đổ tiếp xúc (Contact Shadow)
  setupContactShadow() {
    // Đĩa shadow mềm ngay dưới chân tiếp xúc
    const shadowTextureCanvas = document.createElement('canvas');
    shadowTextureCanvas.width = 128;
    shadowTextureCanvas.height = 128;
    const ctx = shadowTextureCanvas.getContext('2d');
    const grad = ctx.createRadialGradient(64, 64, 10, 64, 64, 60);
    grad.addColorStop(0, 'rgba(0, 0, 0, 0.65)');
    grad.addColorStop(0.5, 'rgba(0, 0, 0, 0.25)');
    grad.addColorStop(1, 'rgba(0, 0, 0, 0)');
    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, 128, 128);

    const shadowTex = new THREE.CanvasTexture(shadowTextureCanvas);
    const contactMat = new THREE.MeshBasicMaterial({
      map: shadowTex,
      transparent: true,
      opacity: 0.85,
      depthWrite: false
    });

    const contactGeo = new THREE.PlaneGeometry(1.4, 1.4);
    this.contactShadowNode = new THREE.Mesh(contactGeo, contactMat);
    this.contactShadowNode.rotation.x = -Math.PI / 2;
    this.contactShadowNode.position.y = 0.003;
    this.root.add(this.contactShadowNode);

    // Mặt phẳng nhận bóng Three.js ShadowMap
    const floorShadowGeo = new THREE.PlaneGeometry(4.0, 4.0);
    const floorShadowMat = new THREE.ShadowMaterial({ opacity: 0.45 });
    this.shadowCatcherNode = new THREE.Mesh(floorShadowGeo, floorShadowMat);
    this.shadowCatcherNode.rotation.x = -Math.PI / 2;
    this.shadowCatcherNode.position.y = 0.002;
    this.shadowCatcherNode.receiveShadow = true;
    this.root.add(this.shadowCatcherNode);
  }

  // Hệ thống Hạt Triệu Hồi (Summon Particles)
  setupSummonParticles() {
    const particleCount = 80;
    const posArray = new Float32Array(particleCount * 3);
    const velocities = [];

    for (let i = 0; i < particleCount; i++) {
      const angle = (i / particleCount) * Math.PI * 2;
      const radius = 0.4 + Math.random() * 0.5;
      posArray[i * 3] = Math.cos(angle) * radius;
      posArray[i * 3 + 1] = Math.random() * 0.1;
      posArray[i * 3 + 2] = Math.sin(angle) * radius;

      velocities.push({
        vx: Math.cos(angle) * 0.02,
        vy: 0.03 + Math.random() * 0.04,
        vz: Math.sin(angle) * 0.02
      });
    }

    const particleGeo = new THREE.BufferGeometry();
    particleGeo.setAttribute('position', new THREE.BufferAttribute(posArray, 3));

    const particleMat = new THREE.PointsMaterial({
      color: 0x00ffcc,
      size: 0.06,
      transparent: true,
      opacity: 0.0,
      blending: THREE.AdditiveBlending
    });

    this.particleSystem = new THREE.Points(particleGeo, particleMat);
    this.particleVelocities = velocities;
    this.particleBasePositions = posArray.slice();
    this.root.add(this.particleSystem);
  }

  triggerSummonEffect() {
    this.isSummoning = true;
    this.summonProgress = 0;
    if (this.particleSystem) {
      this.particleSystem.material.opacity = 1.0;
      // Reset positions
      const pos = this.particleSystem.geometry.attributes.position.array;
      for (let i = 0; i < pos.length; i++) {
        pos[i] = this.particleBasePositions[i];
      }
      this.particleSystem.geometry.attributes.position.needsUpdate = true;
    }
  }

  // Thiết lập trạng thái cầm nhấc (Grabbed)
  setHeld(isHeld) {
    this.isHeld = isHeld;
    if (isHeld) {
      this.targetElevationY = 0.45; // Nhấc bổng robot lên 45cm
    } else {
      this.targetElevationY = 0.0;  // Hạ xuống sàn
    }
  }

  // Điểm sáng chọn (Highlight / Hover / Grabbed)
  setHighlighted(highlighted, isHoverOnly = false) {
    if (this.selectionRingNode) {
      if (highlighted) {
        this.selectionRingNode.material.opacity = isHoverOnly ? 0.35 : 0.95;
        this.selectionRingNode.material.color.setHex(isHoverOnly ? 0x00ccff : 0x00ff88);
      } else {
        this.selectionRingNode.material.opacity = 0.0;
      }
    }
  }

  // Head Tracking: Đầu quay nhìn theo bàn tay thật
  lookAtHand(handWorldX, handWorldY, handWorldZ) {
    // Tính toán góc lệch tương đối so với vị trí đầu
    const dx = handWorldX - this.root.position.x;
    const dy = handWorldY - (this.root.position.y + 1.35 * this.root.scale.y);
    const dz = handWorldZ - this.root.position.z;

    // Giới hạn góc quay tự nhiên: Yaw (ngang) +- 45 độ, Pitch (dọc) +- 30 độ
    const maxYaw = 0.75;  // ~43 độ
    const maxPitch = 0.5; // ~28 độ

    const yaw = Math.atan2(dx, dz) - this.root.rotation.y;
    const pitch = -Math.atan2(dy, Math.hypot(dx, dz));

    this.targetHeadYaw = THREE.MathUtils.clamp(yaw, -maxYaw, maxYaw);
    this.targetHeadPitch = THREE.MathUtils.clamp(pitch, -maxPitch, maxPitch);
  }

  // Phản ứng khi ngón tay chạm / chọc gần đầu robot
  pokeReaction() {
    this.isReactingToTouch = true;
    this.touchReactionTime = 0;
  }

  playAnimation(state) {
    if (this.currentState === state && state !== 'jump' && state !== 'wave') return;
    this.currentState = state;

    if (state === 'jump') {
      this.isJumping = true;
      this.jumpProgress = 0;
    } else if (state === 'wave') {
      this.isWaving = true;
      this.waveProgress = 0;
    }
  }

  update(delta) {
    this.animTime += delta;

    // 1. Cập nhật hiệu ứng vật lý nâng hạ (Elevation Physics & Landing Bounce)
    const elevationSpeed = this.isHeld ? 6.0 : 12.0;
    this.elevationY += (this.targetElevationY - this.elevationY) * Math.min(delta * elevationSpeed, 1.0);

    // Điều chỉnh độ đậm nhạt và kích thước của Contact Shadow theo độ cao
    if (this.contactShadowNode) {
      const heightRatio = Math.max(0, 1.0 - this.elevationY * 1.5);
      this.contactShadowNode.material.opacity = 0.85 * heightRatio;
      const shadowScale = 1.0 + this.elevationY * 0.8;
      this.contactShadowNode.scale.set(shadowScale, shadowScale, 1.0);
    }

    // 2. Cập nhật Head Tracking (LookAt Smooth Lerp)
    this.currentHeadYaw += (this.targetHeadYaw - this.currentHeadYaw) * Math.min(delta * 5.0, 1.0);
    this.currentHeadPitch += (this.targetHeadPitch - this.currentHeadPitch) * Math.min(delta * 5.0, 1.0);

    this.headNode.rotation.y = this.currentHeadYaw;
    this.headPitchNode.rotation.x = this.currentHeadPitch;

    // 3. Hiệu ứng Hạt Triệu Hồi (Summon Particles)
    if (this.isSummoning && this.particleSystem) {
      this.summonProgress += delta * 1.8;
      const positions = this.particleSystem.geometry.attributes.position.array;
      for (let i = 0; i < this.particleVelocities.length; i++) {
        const vel = this.particleVelocities[i];
        positions[i * 3] += vel.vx;
        positions[i * 3 + 1] += vel.vy;
        positions[i * 3 + 2] += vel.vz;
      }
      this.particleSystem.geometry.attributes.position.needsUpdate = true;
      this.particleSystem.rotation.y += delta * 2.5;

      if (this.summonProgress >= 1.0) {
        this.isSummoning = false;
        this.particleSystem.material.opacity = 0.0;
      } else {
        this.particleSystem.material.opacity = 1.0 - this.summonProgress;
      }
    }

    // 4. Phản ứng khi bị chọc / chạm gần đầu (Poke Reaction)
    if (this.isReactingToTouch) {
      this.touchReactionTime += delta * 3.5;
      if (this.touchReactionTime <= Math.PI) {
        // Ngả người ra sau nhún nhảy ngạc nhiên
        this.bodyContainer.position.z = -Math.sin(this.touchReactionTime) * 0.15;
        this.torsoNode.rotation.x = -Math.sin(this.touchReactionTime) * 0.25;
        // Chớp mắt nhanh
        const blink = Math.sin(this.touchReactionTime * 6) > 0 ? 0x00ffcc : 0x006655;
        this.leftEye.material.color.setHex(blink);
        this.rightEye.material.color.setHex(blink);
      } else {
        this.isReactingToTouch = false;
        this.bodyContainer.position.z = 0;
        this.torsoNode.rotation.x = 0;
        this.leftEye.material.color.setHex(0x00ffcc);
        this.rightEye.material.color.setHex(0x00ffcc);
      }
    }

    // 5. Xoay nhẹ Selection ring
    if (this.selectionRingNode && this.selectionRingNode.material.opacity > 0) {
      this.selectionRingNode.rotation.z += delta * 1.5;
    }

    // 6. Trạng thái Đang Bị Nhấc Bổng (Held Mode)
    if (this.isHeld) {
      this.bodyContainer.position.y = this.elevationY;

      // Hai chân co lên đung đưa
      const legDangle = Math.sin(this.animTime * 4.0) * 0.35;
      this.leftLegNode.rotation.x = 0.5 + legDangle;
      this.rightLegNode.rotation.x = 0.5 - legDangle;

      // Hai tay giang ra giữ thăng bằng
      this.leftArmNode.rotation.z = 0.6 + Math.sin(this.animTime * 5.0) * 0.15;
      this.rightArmNode.rotation.z = -0.6 - Math.sin(this.animTime * 5.0) * 0.15;
      this.leftArmNode.rotation.x = 0.2;
      this.rightArmNode.rotation.x = 0.2;
      return;
    }

    // 7. Nhảy (Jump)
    if (this.isJumping) {
      this.jumpProgress += delta * 1.6;
      if (this.jumpProgress <= 1.0) {
        const h = Math.sin(this.jumpProgress * Math.PI) * 1.2;
        this.bodyContainer.position.y = this.elevationY + h;
        this.bodyContainer.rotation.y = this.jumpProgress * Math.PI * 2;
      } else {
        this.isJumping = false;
        this.bodyContainer.position.y = this.elevationY;
        this.bodyContainer.rotation.y = 0;
        this.currentState = 'idle';
      }
      return;
    }

    // 8. Vẫy chào (Wave)
    if (this.isWaving) {
      this.waveProgress += delta * 1.8;
      if (this.waveProgress <= 1.0) {
        const waveAngle = Math.sin(this.waveProgress * Math.PI * 6) * 0.4;
        this.rightArmNode.rotation.z = -2.4 + waveAngle;
        this.rightArmNode.rotation.x = 0.2;
      } else {
        this.isWaving = false;
        this.rightArmNode.rotation.set(0, 0, 0);
        this.currentState = 'idle';
      }
      return;
    }

    // 9. Bước đi (Walk)
    if (this.currentState === 'walk') {
      const stepSpeed = 9.0;
      const legSwing = Math.sin(this.animTime * stepSpeed) * 0.55;
      const armSwing = Math.cos(this.animTime * stepSpeed) * 0.55;

      this.leftLegNode.rotation.x = legSwing;
      this.rightLegNode.rotation.x = -legSwing;
      this.leftLegNode.rotation.z = 0;
      this.rightLegNode.rotation.z = 0;

      this.leftArmNode.rotation.x = -armSwing;
      this.rightArmNode.rotation.x = armSwing;
      this.leftArmNode.rotation.z = 0;
      this.rightArmNode.rotation.z = 0;

      this.bodyContainer.position.y = this.elevationY + Math.abs(Math.sin(this.animTime * stepSpeed)) * 0.08;
      return;
    }

    // 10. Nghỉ (Idle)
    if (this.currentState === 'idle') {
      const breatheSpeed = 2.2;
      const breathe = Math.sin(this.animTime * breatheSpeed);

      this.torsoNode.position.y = 0.75 + breathe * 0.03;
      this.leftArmNode.rotation.x = Math.sin(this.animTime * breatheSpeed) * 0.08;
      this.rightArmNode.rotation.x = -Math.sin(this.animTime * breatheSpeed) * 0.08;
      this.leftArmNode.rotation.z = 0;
      this.rightArmNode.rotation.z = 0;

      this.leftLegNode.rotation.set(0, 0, 0);
      this.rightLegNode.rotation.set(0, 0, 0);
      this.bodyContainer.position.y = this.elevationY;
    }
  }
}
