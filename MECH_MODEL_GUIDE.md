# คู่มือเพิ่ม Model เข้าเกม (Mech Parts & Animation)

เอกสารนี้อธิบายวิธีเพิ่มโมเดล 3D เข้าไปในโปรเจกต์ Godot นี้แบบครบวงจร ตั้งแต่
โครงสร้างพาร์ตแบบโมดูลาร์ วิธีสร้าง/วางไฟล์ `.glb` วิธีผูก `ArmorPart` ไปจนถึงการ
ใส่แอนิเมชันจากภายนอก

---

## 1. โครงสร้างพาร์ตแบบโมดูลาร์

เครื่อง (Mecha) ประกอบจาก 6 ช่อง (slot) แยกชิ้นกัน แต่ละช่องรับ 2 ส่วน:

- **Inner Frame** — โครง/โครงกระดูกกลไกของชิ้นนั้น (เช่น แขนท่อนบน-ท่อนล่าง)
- **Outer Armor** — เกราะที่หุ้มภายนอก (สิ่งที่ผู้เล่นสวม/เปลี่ยน)

| slot          | โหนดหลัก | โหนดท่อนล่าง (ข้อต่อ)  |
| ------------- | ---------------- | ---------------------------------------- |
| `head`      | `Head`         | —                                       |
| `body`      | `Body`         | —                                       |
| `arm_left`  | `ArmLeft`      | `ArmLeft/ForearmLeft` (ข้อศอก)   |
| `arm_right` | `ArmRight`     | `ArmRight/ForearmRight` (ข้อศอก) |
| `leg_left`  | `LegLeft`      | `LegLeft/ShinLeft` (เข่า)          |
| `leg_right` | `LegRight`     | `LegRight/ShinRight` (เข่า)        |

โหลดมาจาก `scenes/mecha/mecha_base.tscn` และถูกประกอบที่ runtime โดย
`PartMeshManager` (`scripts/mecha/part_mesh_manager.gd`):

- `mesh_scene` → instantiate ใส่ `ArmorMesh` (เกราะ)
- `inner_frame_scene` → instantiate ใส่ `FrameMesh` (โครง)

> โมเดล legacy ใน `mecha_base.tscn` (เช่น `Zenisrev` หรือ primitive เดิม) จะถูกซ่อน
> อัตโนมัติโดย `_hide_all_legacy_models()` ไม่ต้องลบเอง

---

## 1b. Socket แบบ Gunpla (ADR 0006)

body กับ leg unit ต้องมี socket ครบเสมอ แขน ขา และหัวจะเสียบเข้าที่ socket เหล่านี้

| ชิ้น | socket ที่ต้องมี | พิกัด |
| --- | --- | --- |
| Body | `Socket_Shoulder_L`, `Socket_Shoulder_R`, `Socket_Neck`, `Socket_Waist` | วัดจาก pivot ของ body |
| Leg unit | `Socket_Waist`, `Socket_Hip_L`, `Socket_Hip_R` | วัดจากพื้นใต้เท้า (y = 0) |

- **ขาเป็นตัวกำหนดความสูง:** ตำแหน่ง body = `Socket_Waist` ของขา ลบ `Socket_Waist` ของ body
  ส่วนแขนและหัววางต่อจาก socket ของ body ห้ามกำหนดความสูงของชิ้นที่อยู่เหนือเอวเอง
- ใน Blender ให้ใส่ Empty ตั้งชื่อตามตารางนี้ทุกตัว ตอน import Godot จะได้ Node3D ชื่อเดียวกัน
  (อ่านได้ด้วย `MechSocketLayout.sockets_from_scene`)
- ค่า socket ของแต่ละ frame อยู่ใน `FrameVariantData` (`BODY_SOCKETS_*`, `LEG_UNIT_SOCKETS_*`)
  ตาราง `*_REST` สร้างจาก socket อัตโนมัติ ห้ามแก้ตารางนี้ด้วยมือ
- ใน `mecha_base.tscn` จะเห็น marker อยู่ที่ `Body/Socket_*` และ `LegUnit/Socket_*`

---

## 2. วิธีที่เกมรู้จัก "พาร์ตหนึ่งชิ้น" — ไฟล์ ArmorPart

ทุกพาร์ตถูกนิยามด้วยไฟล์ Resource ชนิด `ArmorPart`
(`resources/mech/armor_part.gd`) ซึ่งมี field ต่อไปนี้:

| field                         | ความหมาย                                     |
| ----------------------------- | ---------------------------------------------------- |
| `part_name`                 | ชื่อพาร์ต                                   |
| `slot_id`                   | ช่อง slot (`arm_left`, `body`, ...)          |
| `mesh_scene`                | `PackedScene` ของเกราะชั้นนอก       |
| `inner_frame_scene`         | `PackedScene` ของโครง/ชั้นใน          |
| `max_hp` / `max_frame_hp` | HP ของเกราะ / โครง                       |
| `weight`                    | น้ำหนัก                                       |
| `armor_class`               | ค่าป้องกัน                                 |
| `break_threshold`           | สัดส่วน HP ที่พาร์ตจะแตก         |
| `part_color`                | สีที่ใช้แทน (ตอนยังไม่มี mesh) |
| `icon`                      | ไอคอนใน UI                                    |

ตัวอย่าง `resources/mech/parts/arm_left/arm_left_001.tres`:

```text
[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://resources/mech/armor_part.gd" id="1"]

[resource]
script = ExtResource("1")
part_name = "Barbatos Left Shoulder Guard"
slot_id = "arm_left"
max_hp = 25.0
max_frame_hp = 25.0
weight = 6.0
armor_class = 15.0
break_threshold = 0.3
part_color = Color(0.9, 0.9, 0.95, 1)
```

---

## 3. โฟลเดอร์รับ assets — วางไฟล์ตรงนี้

```
scenes/mecha/parts/
  ├── head/          ← .glb เกราะหัว
  ├── body/          ← .glb เกราะลำตัว
  ├── arm_left/      ← .glb เกราะแขนซ้าย
  ├── arm_right/     ← .glb เกราะแขนขวา
  ├── leg_left/      ← .glb เกราะขาซ้าย
  └── leg_right/     ← .glb เกราะขาขวา
scenes/mecha/animations/   ← .glb ไฟล์แอนิเมชัน (ถ้าต้องการ)
resources/mech/parts/{slot}/{id}.tres   ← ArmorPart ผูก mesh (แก้ตรงนี้)
```

---

## 4. ขั้นตอนเพิ่มพาร์ตใหม่ (ทำตามลำดับ)

### 4.1 เตรียมโมเดล (Blender / Maya / ฯลฯ)

แนะนำ export เป็น **glTF 2.0 (.glb)**:

- หน่วยเป็น **เมตร** และหันหน้าไปทาง **-Z** (ทิศที่ Godot ใช้เป็นหน้า)
- **Orientation** ตั้ง `Forward: -Z, Up: +Y`
- **Scale**: ใช้สเกล **1:1 True Meters** กับขนาดเกม — **MechaBase root scale 1.382 (`MechaScaleSystem.ROOT_SCALE`), FrameMesh/ArmorMesh containers scale 1.68 (global x2.32176)** วัด rest-pose จริง headless (audit 2026-11-01): ต่ำสุด (foot roller) ~0.24m, สูงสุด (CH_RollBar) 6.643m = **สูงจริง ~6.40m** (คน 1.8m ratio ~3.56x) ปั้นที่ 1 unit = 1 เมตรแล้ว import ที่ `scale 1.0` ได้เลย (Blender armor โดน counter-scale ด้วย INV_WORLD_SCALE เหลือ net x1.382)
  - ต้นแบบอยู่ที่ `exports/procedural_innerframe_local.glb` (true scale) ให้ import แล้ว pivot อยู่ที่ `JNT_*` (Head/Body/ArmLeft ฯลฯ) ที่ `3.864m` สูง
- แยกท่อนบน/ท่อนล่างให้ pivot อยู่ที่ข้อต่อ (ต้นแขน pivot ที่ไหล่, ท่อนปลาย pivot ที่ศอก ฯลฯ)
- ถ้าเป็นเกราะชั้นเดียว (ไม่แยกโครง) ให้ระบุแค่ `mesh_scene` ก็พอ ส่วน `inner_frame_scene`
  จะยังใช้ตัวสร้าง procedural อัตโนมัติแทน

### 4.1b ล้างโมเดล AI (Hunyuan3D → เกราะเหลี่ยม + สมมาตร)

ไฟล์ `.glb` จาก image-to-3D จะผิวปั้นดิน (smooth shading + รอยซ้อนที่ข้อต่อ)
ล้างใน Blender ตามลำดับนี้ก่อน export จริง:

1. **Shade Flat + Edge Split:** เลือก mesh → `Shade Flat` → modifier/option
   `Edge Split` มุม `~30°` — เกราะจะอ่านเป็นแผ่นเหลี่ยมทันที
   (เข้ากับ art อนิเมะสีแบน ไม่ต้องเพิ่มความละเอียด mesh)
2. **ผ่าครึ่ง + Mirror (master สมมาตร):** `Bisect` ที่ `X=0` ลบครึ่งหนึ่งทิ้ง →
   เติม `Mirror modifier` แกน X → Apply → `Recalc Normals Outside`
   (ล็อกสมมาตร 100% + แก้แค่ครึ่งเดียว; ห้ามใช้แค่ `scale -1` ใน engine
   เพราะ normal/winding จะกลับด้าน)
3. **Trim ส่วนเกิน + วาง pivot:** ลบหน้าที่เกินจากชิ้นข้างเคียง
   (รอยซ้อนที่ข้อต่อโดนเกราะทับมองไม่เห็นอยู่แล้ว เหลือไว้ได้นิดหน่อย) แล้วตั้ง
   pivot ที่ข้อต่อตามข้อ 4.1 (ไหล่/ศอก/สะโพก/เข่า/คอ)
4. ค่อย export `.glb` (`Forward: -Z, Up: +Y`, Apply Transforms) แล้วทำข้อ 4.2 ต่อ

### 4.1c เกราะปรับขนาดตามโครงใน (FitCavity, opt-in)

เกราะแต่ละท่อน (ท่อนบน / ท่อนล่าง / เท้า) ปรับขนาดให้พอดีกับโครงในที่ใส่อยู่ได้เอง
ถ้าไฟล์เกราะมี empty ชื่อ **`FitCavity`** (โค้ด: `scripts/mecha/armor_frame_fit.gd`,
เรียกจาก `PartMeshManager._fit_armor_to_frame`)

- ใน Blender: เพิ่ม Empty แบบ **Cube** (display size 1) ตั้งชื่อ `FitCavity` วางให้ครอบ
  "โพรงด้านใน" ที่ออกแบบไว้ (ขนาดโครงในบวกระยะเผื่อ) — ระบบอ่านกล่อง `[-1, 1]` ของ empty
  ตาม transform ของมัน จึงใช้ scale ของ empty กำหนดขนาดโพรง
- ตอนติดตั้ง ระบบวัดกรอบของโครงในท่อนเดียวกัน แล้ว scale เกราะทีละแกนให้โพรง = โครง +
  `CLEARANCE` (3 ซม. ต่อด้าน) โดย **scale รอบ pivot ข้อต่อ** (origin ของท่อน) ข้อต่อจึงไม่เลื่อน
- scale ถูกจำกัดที่ `0.85–1.25` ถ้าโครงต่างจากที่ออกแบบมากกว่านี้ ให้ทำเกราะอีกรุ่นแทนการยืด
- เกราะที่ **ไม่มี** `FitCavity` จะไม่ถูกแตะเลย (พฤติกรรมเดิม)
- **Standard Frame (skinned):** โครงในถูกวาดด้วยโมเดล skinned ส่วน `ArmorMesh` ของแต่ละ
  pivot จะเกาะกระดูกที่ตรงกัน (`AttackRigDisplay.follow_armor`, ตาราง `ARMOR_FOLLOW`) ทั้งตอน
  เดินและตอนเล่นท่าโจมตี และเกราะที่มี `FitCavity` จะปรับขนาดตาม mesh ของท่อนนั้นในโมเดล
  skinned (เช่น `Arm_L_Forearm`) เมื่อออกจากโหมด skinned เกราะจะกลับไปที่ pivot และปรับขนาด
  ตาม pivot frame อีกครั้ง
- การปรับเริ่มจาก transform เดิมทุกครั้ง จึงปรับซ้ำ (pivot ↔ skinned) ได้โดยไม่ scale ซ้อน
- ข้อจำกัด: เป็นการ scale ตรงๆ รายละเอียดอย่างสกรูจะยืดตามเล็กน้อย และเกราะเป็นชิ้นแข็ง
  เกาะกระดูกเดียวต่อท่อน (ไม่ skinned)
- เทส: `test/unit/armor_frame_fit_verify.tscn`, `test/unit/skinned_armor_follow_verify.tscn`

### 4.1c.1 เกราะขนาดคงที่ ขยายเฉพาะตอนเฟรมใหญ่กว่า (FitRoom) — ADR 0015

ใส่ empty แบบ Cube ชื่อ **`FitRoom`** (หลายชิ้นในไฟล์เดียวใช้ `FitRoom_<ชื่อ mesh>`) ให้เท่ากับ **ที่ว่างข้างในเกราะ** ช่วงที่ผนังตรง

- เฟรมเล็กกว่าที่ว่าง: เกราะใช้ขนาดที่ปั้นไว้ ทุกเฟรมจึงใหญ่เท่ากัน
- เฟรมใหญ่กว่า: ขยายเฉพาะแกนที่ไม่พอ (กว้างหรือลึก) ไม่ยืดความยาว ไม่เกิน 1.8 เท่า
- วัดจากผิวจริงของเฟรมระหว่างปลายล่างกับปลายบนของ empty
- ถ้ามีทั้ง `FitCavity` และ `FitRoom` เกมใช้ `FitCavity`

### 4.1d เกราะที่ปั้นใหม่ด้วย script (ตัวอย่างอ้างอิง: WA-45 Bulwark / WA-38 Drover)

- `use_blender_models` ปิดอยู่ เกราะทุกชุดจึงวาดแบบ procedural ยกเว้นพาร์ตที่ตั้ง
  `use_authored_mesh = true` ใน `.tres` ซึ่งจะใช้ model จริง
- สร้างไฟล์: `pip install bpy==5.3.1` แล้ว `python tools/armor/build_armor.py [bulwark|drover|sentry|tankmech] [slot]`
  (รูปทรงแยกไฟล์ละชุดใน `tools/armor/` กฎขนาดที่ทุกชุดใช้ร่วมกันอยู่ใน `limbs.py`)
- ทุกชุดใช้ `FitRoom` (ข้อ 4.1c.1) เฟรมโผล่ตามข้อต่อและร่องระหว่างแผ่นได้ แต่ห้ามทะลุกลางแผ่น
- เท้าต้องแยกเป็น `FootShell` กับ `ToeShell` เพื่อให้ปลายเท้างอได้ (ADR 0013)
- มือเป็นของเฟรม (`tools/frames/frame_hands.py`, ADR 0016) เกราะไม่ต้องทำมือ แต่ปลอกข้อมือต้องสั้นกว่า 1.18 ม. ใต้ศอก
- GLB เดียวต่อพาร์ต ลูกชั้นแรกชื่อมี `Forearm` / `Shin` / `Foot` จะถูกย้ายไปข้อต่อของมันเอง
  ต้องปั้นเทียบ pivot ของข้อต่อนั้นและไม่มี transform ค้าง
- ขาทั้งสองข้างใช้ model เดียวกัน (slot `leg`) จึงต้องสมมาตรซ้าย-ขวา
- ประตูห้องนักบิน (ด้านหลัง) ต้องชื่อ `HatchRear` ชิ้นอื่นของลำตัวจะอยู่กับที่
- ขนาดมาตรฐาน (ADR 0009) หน่วยเมตร สเกล 1.0 ปั้นเท่าขนาดจริงได้เลย ไม่ต้องคูณอะไรเพิ่ม:
  เอว (0, 4.251) สะโพก (±0.74, 3.751) เข่า 1.675 ใต้สะโพก ข้อเท้า 1.6135 ใต้เข่า (0.4625 เหนือพื้น)
  ไหล่ ±1.42 สูง 5.322 ศอก 1.05 ใต้ไหล่ กำปั้น 1.05 ใต้ศอก จุดหมุนลำตัวสูง 5.091
- ห้องนักบินอยู่หลังกระดูกสันหลัง ขนาดตายตัวตามโมเดลนักบินตัวจริงที่นั่งอยู่ ห้ามเล็กกว่านี้
- mesh `pauldron_shell` จะถูกแขวนกับ `FloatingPauldron` ให้กล่องไหล่อยู่เกือบระดับเวลายกแขน
- ทุกเฟรมวาดบน pivot โมเดล skinned ของ Standard เหลือหน้าที่เป็นแหล่งท่าฟันที่ซ่อนอยู่
- แขนต้องมี mesh ชื่อมีคำว่า `pauldron` ไม่อย่างนั้นเกมจะเติมกล่องไหล่ให้

### 4.2 วางไฟล์ + import

1. นำ `.glb` ไปวางในโฟลเดอร์ตาม slot (ข้อ 3)
2. รัน import ให้ Godot รู้จัก:
   ```
   Godot_v4.6.2-stable_win64_console.exe --headless --import --path .
   ```
3. เปิด Godot Editor → ตรวจที่ `FileSystem` ว่า `.glb` ถูก import เป็น `PackedScene` แล้ว

### 4.3 ผูก ArmorPart

เปิดไฟล์ `resources/mech/parts/{slot}/{id}.tres` ของพาร์ตนั้น (เช่น `body_001.tres`)
แล้วตั้ง:

```text
mesh_scene = ExtResource("...")        # ลาก .glb เกราะมาใส่
inner_frame_scene = ExtResource("...") # (optional) ลาก .glb โครงมาใส่
```

หรือถ้าจะสร้างพาร์ตใหม่ทั้งตัว: ก็อป `.tres` เดิมมาเปลี่ยนชื่อไฟล์ + แก้ `part_name`,
`slot_id`, ตั้งค่าสถิติ แล้วตั้ง `mesh_scene`

> เกม resolve path ของ `.tres` เองตาม convention
> `res://resources/mech/parts/{slot}/{id}.tres` (ฟังก์ชัน `_convention_part_path`
> ใน `part_mesh_manager.gd`) — แค่ drop ไฟล์ `.tres` ลงโฟลเดอร์ + มี id อยู่ใน catalog
> ก็ render ได้ทันที โดยไม่ต้องแก้โค้ด

### 4.4 (ถ้ามี) เพิ่ม id ใหม่ใน catalog

Catalog อยู่ที่ `resources/data/mech_catalogs.tres` → `armor_catalog[slot]` เป็น list
ของ entry ที่มี `id`, `name`, `path`, `hp`, `armor`, `weight`, `color`, `type`

- `path` ต้องชี้ไปไฟล์ `.tres` ที่สร้างในข้อ 4.3
- ถ้าไม่ระบุ `path` ระบบจะ fallback หา `.tres` ตาม convention อัตโนมัติ

---

## 5. แอนิเมชันจากภายนอก (skinned parts)

ปัจจุบันเกมใช้แอนิเมชัน procedural (หมุน pivot โหนดตามโค้ด) เป็นค่าเริ่มต้นอยู่แล้ว
สามารถสลับไปใช้แอนิเมชันจากไฟล์ (Blender/Mixamo) ได้โดยไม่ต้องแตะเกมเพลย์

### 5.1 ตั้งสเกเลตันให้ตรงกับ convention

ระบบใช้ `Skeleton3D` โหนดชื่อ `Rig` ใน `mecha_base.tscn` ขับทุกพาร์ตพร้อมกัน
ดังนั้นทุกพาร์ตที่ทำ skin animation **ต้อง rig เข้ากับชื่อกระดูกเดียวกัน**
(ดู `scripts/mecha/mecha_rig.gd`):

```
Bone_Head        Bone_Neck
Bone_Torso       Bone_Hip
Bone_UpperArm_L  Bone_UpperArm_R
Bone_LowerArm_L  Bone_LowerArm_R
Bone_Hand_L      Bone_Hand_R
Bone_Thigh_L     Bone_Thigh_R
Bone_Shin_L      Bone_Shin_R
Bone_Foot_L      Bone_Foot_R
```

### 5.2 ใส่คลิปแอนิเมชัน

วางไฟล์ `.glb` ที่ฝังคลิปไว้ใน `scenes/mecha/animations/` Godot import คลิป
เข้าสู่ `AnimationPlayer` อัตโนมัติ ต้องตั้งชื่อคลิปให้ตรงกับรายการนี้:

```
idle, run, jump_launch, jump_fall, land, kneel,
core_breach, shield_raise, roller_dash, recoil
```

### 5.3 เปิดใช้งาน

ใน `mecha_base.tscn` โหนด `AnimationSystem` มี export ชื่อ
`use_clip_animation` (`scripts/mecha/mecha_animation.gd`):

- ตั้งเป็น `true` → เล่นจากคลิป
- ถ้ายังไม่มีคลิปใน `AnimationPlayer` ระบบจะ fallback กลับไป procedural อัตโนมัติ
  (ปลอดภัยที่จะเปิดทิ้งไว้ก่อน)

---

## 6. Checklist ส่งงาน

- [ ] `.glb` อยู่ในโฟลเดอร์ slot ที่ถูก (`scenes/mecha/parts/{slot}/`)
- [ ] `.tres` มี `mesh_scene` ชี้ไป `.glb` (หรือไม่มี mesh = ใช้ procedural แทน)
- [ ] (ถ้าใหม่) catalog มี entry ชี้ `path` ไป `.tres`
- [ ] รัน import แล้ว (`--headless --import --path .`)
- [ ] รันเทสที่เกี่ยวข้อง:
  - `test/unit/mecha_kneel_verify.tscn`
  - `test/unit/hangar_panels_verify.tscn`
  - `test/unit/enemy_shield_verify.tscn`
  - `test/unit/ally_loadout_verify.tscn`
- [ ] commit + push (ตาม AGENTS.md)

---

## 7. ไฟล์/โค้ดที่เกี่ยวข้อง

| ไฟล์                                              | หน้าที่                                                               |
| ----------------------------------------------------- | ---------------------------------------------------------------------------- |
| `resources/mech/armor_part.gd`                      | class`ArmorPart` (field ทั้งหมดของพาร์ต)                    |
| `resources/mech/parts/{slot}/{id}.tres`             | พาร์ตทีละ id — แก้ตรงนี้เพื่อผูก mesh             |
| `resources/data/mech_catalogs.tres`                 | catalog ของเกราะในเกม                                           |
| `scripts/mecha/part_mesh_manager.gd`                | ประกอบพาร์ต + resolve`.tres` ตาม convention                  |
| `scripts/mecha/mecha_rig.gd`                        | convention ชื่อกระดูก + ชื่อคลิป + โฟลเดอร์ assets |
| `scripts/mecha/mecha_animation.gd`                  | procedural ปัจจุบัน + ตัวเปิดคลิป`use_clip_animation`   |
| `scenes/mecha/mecha_base.tscn`                      | โครงโหนด (`Head/Body/Arm*/Leg*`, `Rig`, `AnimationPlayer`)     |
| `scenes/mecha/parts/`, `scenes/mecha/animations/` | โฟลเดอร์วาง`.glb`                                               |

## Authoring size (1 unit = 1 m)

- ขนาดอ้างอิงคือ Standard Frame แบบ skinned ที่แสดงในเกม (สูงประมาณ 6.6 ม., ตรงกับ `TRUE_HEIGHT` 6.643
  ใน `scripts/systems/mecha_scale_system.gd`)
- ไฟล์อ้างอิงสำหรับ Blender: `assets/reference/standard_frame_1m.glb` มี node แม่ scale 1.0365 ไว้แล้ว
  (= `ROOT_SCALE` 1.382 × `DISPLAY_SCALE` 0.75 ของ AttackRigDisplay) เมื่อ import ที่ scale 1 ได้ขนาดเมตรจริง
- ตอนปั้นชิ้นส่วนใหม่ ให้ใช้ไฟล์นี้เป็นตัววัดและ export เป็นเมตร (ไม่ต้องคูณเอง)
- หมายเหตุ: ค่า scale ในโค้ดยังคูณซ้อนกันอยู่ (ROOT, container 1.68, DISPLAY) รวมเป็นหนึ่งเดียวตาม
  WORK_HANDOFF §20 Step 2 ซึ่งยังไม่ได้ทำ
