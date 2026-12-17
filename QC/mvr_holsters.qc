// Upstream body hotspots: shoulders 3/4, hips 5/6, torso 8/9.
// Keep the engine's named fields so its existing holster rendering and climbing arbitration work.
void(float hand, float delay, float duration, float frequency, float amplitude) haptic = #0;
.float mvr_load_hover, mvr_load_hover_previous;

void(float off) MVR_LoadHover =
{
    self.mvr_load_hover |= off ? 1 : 2;
}

void() MVR_LoadHoverFeedback =
{
    // Only pulse the hand entering a load zone this frame.
    float entered = self.mvr_load_hover & ~self.mvr_load_hover_previous;
    if (entered & 1) haptic(0, 0, 0.05, 0, 0.45);
    if (entered & 2) haptic(1, 0, 0.05, 0, 0.45);
    self.mvr_load_hover_previous = self.mvr_load_hover;
    self.mvr_load_hover = 0;
}

.entity mvr_holsters[6];
.float holsterweapon0, holsterweapon1, holsterweapon2, holsterweapon3, holsterweapon4, holsterweapon5;
.string holsterweaponmodel0, holsterweaponmodel1, holsterweaponmodel2, holsterweaponmodel3, holsterweaponmodel4, holsterweaponmodel5;
.float mvr_hover_main, mvr_hover_off, mvr_holster_used, mvr_drawing;
.float mvr_holster_buzz_main, mvr_holster_buzz_off;
.entity mvr_offweapon;
.float mvr_gripped_main, mvr_gripped_off;
.float mvr_pistol_load_saved;

// The engine records the supporting palm and weapon relative to its controller.
// Engine hand indices are main 1, off 0, the reverse of the QC "off" argument.
.float weaponflags, weaponflags2;
const float MVR_FOREGRIP_CARRIED = 2;
const float MVR_CARRIED_GRIP = 10;
float(entity player, float hand) weaponanygrip = #0;
vector(entity player, float hand, float what) weapondrawnpose = #0;

float(float off) MVR_Carrying =
{
    return (off ? self.weaponflags2 : self.weaponflags) & MVR_FOREGRIP_CARRIED;
}

// A carried model's origin is still its handle. Release it from there, using
// the pitch convention of a loose Monolith model.
vector(float off, entity gun) MVR_WeaponDropPose =
{
    if (MVR_Carrying(off) && weapondrawnpose(self, !off, 2)) {
        gun.angles = weapondrawnpose(self, !off, 1);
        gun.angles_x = -gun.angles_x;
        return weapondrawnpose(self, !off, 0);
    }
    gun.angles = off ? self.offhandrot : self.handrot;
    return off ? self.offhandpos : self.handpos;
}

float(entity player) MVR_WalkoverWithWeapon =
{
    return (player.vrbits0 & MVR_TRACKED) && !player.mvr_grabbing_weapon &&
           ((player.weapon && player.weapon != IT_NO_WEAPON) ||
            (player.weapon2 && player.weapon2 != IT_NO_WEAPON));
}

float(float hotspot) MVR_HolsterIndex =
{
    if (hotspot >= 3 && hotspot <= 6) return hotspot-3;
    if (hotspot == 8 || hotspot == 9) return hotspot-4;
    return -1;
}

void(float slot) MVR_SyncHolster =
{
    entity gun = self.mvr_holsters[slot];
    float id = gun ? gun.weapon : 0;
    string mdl = gun ? gun.weaponmodel : string_null;
    if (slot == 0) { self.holsterweapon0 = id; self.holsterweaponmodel0 = mdl; }
    if (slot == 1) { self.holsterweapon1 = id; self.holsterweaponmodel1 = mdl; }
    if (slot == 2) { self.holsterweapon2 = id; self.holsterweaponmodel2 = mdl; }
    if (slot == 3) { self.holsterweapon3 = id; self.holsterweaponmodel3 = mdl; }
    if (slot == 4) { self.holsterweapon4 = id; self.holsterweaponmodel4 = mdl; }
    if (slot == 5) { self.holsterweapon5 = id; self.holsterweaponmodel5 = mdl; }
}

float(float id) MVR_WeaponStored =
{
    if (self.mvr_drawing || id == IT_NO_WEAPON) return FALSE;
    if (id == IT_NAILGUN && self.nail_main) return FALSE;
    if (id == IT_NAILGUN && self.nail_off) return TRUE;
    // A pistol with its own load can coexist with the selectable pistol in inventory.
    if (self.mvr_offweapon && self.mvr_offweapon.weapon == id &&
        (!self.mvr_offweapon.mvr_pistol_load_saved || !(self.items & IT_SHOTGUN))) return TRUE;
    for (float i = 0; i < 6; i += 1)
        if (self.mvr_holsters[i] && self.mvr_holsters[i].weapon == id &&
            (!self.mvr_holsters[i].mvr_pistol_load_saved || !(self.items & IT_SHOTGUN))) return TRUE;
    return FALSE;
}

void(float off, float hover, float oldhover) MVR_HolsterBuzz =
{
    if (!hover) return;
    float hand = off ? 0 : 1;
    float mode = cvar("vr_holster_haptics");
    if (mode == 1) {
        float nextBuzz = off ? self.mvr_holster_buzz_off : self.mvr_holster_buzz_main;
        if (hover == oldhover && time < nextBuzz) return;
        haptic(hand, 0, 0.1, 0, 0.25);
        if (off) self.mvr_holster_buzz_off = time + 0.08;
        else self.mvr_holster_buzz_main = time + 0.08;
    } else if (mode == 2 && hover != oldhover) {
        float duration = min(0.6, max(0.05, cvar("vr_holster_haptic_time")));
        haptic(hand, 0, duration, 0, 0.65);
    }
}

void(float off, entity gun) MVR_HolsterEquip =
{
    // Upgrade weapon entities from saves made before tracked grip models.
    if (gun.weapon == IT_SHOTGUN) {
        MVR_ClearPistolSlide(gun);
        gun.mvr_pistol_anim_end = 0;
        gun.weaponmodel = MVR_HolsterModel(IT_SHOTGUN, FALSE);
        if (!off && gun.mvr_pistol_load_saved) MVR_MoveGunLoad(IT_SHOTGUN, gun, self);
    }
    if (MVR_MeleeKind(gun.weapon)) gun.weaponmodel = MVR_MeleeModel(MVR_MeleeKind(gun.weapon));
    if (off) {
        self.weaponflags2 &~= MVR_FOREGRIP_CARRIED;
        gun.wrench_sample = gun.wrench_swinging = 0;
        self.weapon2 = gun.weapon;
        self.weaponmodel2 = gun.weaponmodel;
        self.weaponframe2 = gun.frame;
        if (gun.weapon == IT_NAILGUN) self.nail_off = gun;
        else self.mvr_offweapon = gun;
    } else {
        self.mvr_drawing = TRUE;
        if (!MVR_MeleeKind(gun.weapon) && !KnightWeapon(gun.weapon)) self.items |= gun.weapon;
        W_ChangeWeapon(gun.weapon, TRUE);
        self.mvr_drawing = FALSE;
        self.weaponmodel = gun.weaponmodel;
        self.weaponframe = gun.frame;
        if (gun.weapon == IT_NAILGUN) {
            self.nail_main = gun;
            gun.classname = "mvr_held_nailgun";
        }
        else remove(gun); // Other weapons' reload state remains in the player's per-weapon fields.
    }
}

void(float id) MVR_EquipOffPickup =
{
    entity gun = spawn();
    gun.owner = self;
    gun.classname = "mvr_carried_weapon";
    gun.weapon = id;
    gun.weaponmodel = MVR_HolsterModel(id, FALSE);
    MVR_HolsterEquip(TRUE, gun);
}

void(float id, entity src, entity dst) MVR_MoveGunLoad =
{
    if (id == IT_SHOTGUN) {
        MVR_ClearPistolSlide(src);
        dst.pistol_ammo_count = src.pistol_ammo_count;
        src.pistol_ammo_count = 0;
        dst.mvr_pistol_phase = src.mvr_pistol_phase;
        src.mvr_pistol_phase = 0;
        dst.mvr_seated_rounds = src.mvr_seated_rounds;
        src.mvr_seated_rounds = 0;
    }
    if (id == IT_SUPER_SHOTGUN) {
        dst.flak_tube = src.flak_tube;
        src.flak_tube = 0;
        dst.flak_chamber = src.flak_chamber;
        src.flak_chamber = 0;
        dst.flak_rack = src.flak_rack;
        src.flak_rack = 0;
    }
    if (id == IT_SUPER_NAILGUN) {
        dst.rebar_rounds = src.rebar_rounds;
        src.rebar_rounds = 0;
        dst.rebar_live = src.rebar_live;
        src.rebar_live = 0;
    }
    if (id == IT_GRENADE_LAUNCHER) {
        dst.gren_loaded = src.gren_loaded;
        src.gren_loaded = 0;
    }
    if (id == IT_ROCKET_LAUNCHER) {
        dst.mmml_loaded = src.mmml_loaded;
        src.mmml_loaded = 0;
    }
    if (KnightWeapon(id)) {
        float k = id - WID_TRENCH;
        dst.knight_loaded[k] = src.knight_loaded[k];
        dst.knight_ready[k] = src.knight_ready[k];
        src.knight_ready[k] = src.knight_loaded[k] = 0;
    }
}

void(entity player, float id, float add) MVR_SetGunOwned =
{
    if (KnightWeapon(id)) {
        float bit = KnightBit(id-WID_TRENCH);
        if (add) player.knight_owned |= bit;
        else player.knight_owned &~= bit;
    } else if (MVR_MeleeKind(id)) {
        if (add) player.melee_owned |= MVR_MeleeKind(id);
        else player.melee_owned &~= MVR_MeleeKind(id);
    } else if (add) player.items |= id;
    else player.items &~= id;
}

void(entity gun, vector pos) MVR_PutWeaponDown =
{
    gun.classname = "mvr_loose_weapon";
    gun.owner = world;
    gun.flags &~= FL_ONGROUND;
    gun.groundentity = world;
    gun.vr_rigid = TRUE;
    gun.movetype = MOVETYPE_TOSS;
    gun.solid = SOLID_TRIGGER;
    setmodel(gun, gun.weaponmodel);
    setsize(gun, '-3 -3 -3', '3 3 3');
    setorigin(gun, pos);
}

float(float off, entity gun) MVR_CanDrawWeapon =
{
    if (gun.weapon == IT_SHOTGUN && gun.mvr_pistol_load_saved)
        return off || !(self.items & IT_SHOTGUN);
    return TRUE;
}

vector(entity item) modelcentre = #0;

float(entity item) MVR_IsLooseWeapon =
{
    return item.classname == "mvr_loose_weapon" || item.classname == "mvr_loose_nailgun" ||
           item.classname == "mvr_melee_pickup";
}

float(vector palm, vector point, float loose) MVR_TraceGrabPoint =
{
    traceline(palm, point, TRUE, self);
    if (!trace_startsolid && trace_fraction == 1) return TRUE;
    // A resting gun can overlap the floor slightly. Try its exposed upper side.
    if (!loose || trace_startsolid || trace_plane_normal_z < 0.6 ||
        vlen(point - trace_endpos) > 8) return FALSE;
    traceline(palm, point + '0 0 8', TRUE, self);
    return !trace_startsolid && trace_fraction == 1;
}

float(float off, entity gun) MVR_CanPickUpLooseWeapon =
{
    float held = off ? self.weapon2 : self.weapon;
    if (gun.solid != SOLID_TRIGGER || (held && held != IT_NO_WEAPON)) return FALSE;
    if (gun.classname == "mvr_melee_pickup") return !(self.melee_owned & gun.melee_kind);
    if (gun.weapon == IT_NAILGUN) return off ? !self.nail_off : !self.nail_main;
    if (gun.weapon == IT_SHOTGUN) return off || !(self.items & IT_SHOTGUN);
    return !MVR_WeaponStored(gun.weapon) && !(off && self.weapon == gun.weapon);
}

void(float off, entity gun) MVR_PickUpLooseWeapon =
{
    if (gun.classname == "mvr_melee_pickup") {
        gun.weapon = gun.melee_kind == MVR_MACE ? WID_MACE : WID_GREATSWORD;
        gun.weaponmodel = MVR_MeleeModel(gun.melee_kind);
        gun.touch = SUB_Null;
        sound(self, CHAN_ITEM, "weapons/pkup.wav", 1, ATTN_NORM);
    }
    gun.classname = gun.weapon == IT_NAILGUN ? "mvr_held_nailgun" : "mvr_carried_weapon";
    gun.owner = self;
    gun.movetype = MOVETYPE_NONE;
    gun.vr_rigid = FALSE;
    gun.flags &~= FL_ONGROUND;
    gun.velocity = gun.avelocity = '0 0 0';
    gun.solid = SOLID_NOT;
    gun.modelindex = 0;
    gun.model = string_null;
    if (gun.weapon == IT_NAILGUN) gun.weaponmodel = MVR_NailModel(gun);
    if (gun.weapon == IT_SHOTGUN) gun.mvr_pistol_load_saved = TRUE;
    else if (gun.weapon != IT_NAILGUN) {
        MVR_SetGunOwned(self, gun.weapon, TRUE);
        MVR_MoveGunLoad(gun.weapon, gun, self);
        if (gun.ammo_shells || gun.ammo_nails || gun.ammo_rockets || gun.ammo_cells) {
            self.ammo_shells += gun.ammo_shells;
            self.ammo_nails += gun.ammo_nails;
            self.ammo_rockets += gun.ammo_rockets;
            self.ammo_cells += gun.ammo_cells;
            gun.ammo_shells = gun.ammo_nails = gun.ammo_rockets = gun.ammo_cells = 0;
            bound_ammo(self);
        }
    }
    MVR_HolsterEquip(off, gun);
}

// A stow and a handoff detach the same physical item, including any saved load.
entity(float off, float id) MVR_DetachWeapon =
{
    entity gun = off ? self.nail_off : self.nail_main;
    if (id != IT_NAILGUN) gun = off ? self.mvr_offweapon : spawn();
    if (!gun) return world;
    gun.weapon = id;
    gun.weaponmodel = off ? self.weaponmodel2 : self.weaponmodel;
    gun.frame = off ? self.weaponframe2 : self.weaponframe;
    if (gun.spiker) gun.spiker_mag_grab = gun.nail_trigger = gun.nail_pull = gun.nail_full = 0;
    gun.owner = self;
    gun.solid = SOLID_NOT;
    gun.movetype = MOVETYPE_NONE;
    gun.model = string_null;
    gun.modelindex = 0;
    if (id == IT_SHOTGUN && !gun.mvr_pistol_load_saved) {
        MVR_MoveGunLoad(id, self, gun);
        gun.mvr_pistol_load_saved = TRUE;
        MVR_SetGunOwned(self, id, FALSE);
    }
    if (off) {
        self.weaponflags2 &~= MVR_FOREGRIP_CARRIED;
        if (self.mvr_offweapon && self.mvr_offweapon != gun) remove(self.mvr_offweapon);
        self.mvr_offweapon = self.nail_off = world;
        self.weapon2 = self.weaponframe2 = 0;
        self.weaponmodel2 = string_null;
    } else {
        if (id == IT_NAILGUN) {
            self.nail_main = world;
            self.items &~= IT_NAILGUN;
        }
        W_ChangeWeapon(IT_NO_WEAPON, TRUE);
    }
    return gun;
}

void(float off, float slot, float id) MVR_StowWeapon =
{
    entity gun = MVR_DetachWeapon(off, id);
    if (!gun) return;
    gun.classname = "mvr_holstered_weapon";
    self.mvr_holsters[slot] = gun;
    self.mvr_holster_used |= off ? 1 : 2;
    MVR_SyncHolster(slot);
    sound(self, CHAN_AUTO, "vr/reload_mag_in.wav", 0.55, ATTN_NORM);
}

void() MVR_StowBerserkWeapons =
{
    for (float off = 0; off <= 1; off++) {
        float id = off ? self.weapon2 : self.weapon;
        if (!id || id == IT_NO_WEAPON) continue;
        for (float slot = 0; slot < 6; slot++) {
            if (self.mvr_holsters[slot]) continue;
            MVR_StowWeapon(off, slot, id);
            break;
        }
    }
}

float(float off, float id, float carry) MVR_TransferWeapon =
{
    if (off && !MVR_CanDrawWeapon(FALSE, self.nail_off ? self.nail_off : self.mvr_offweapon)) return FALSE;

    float mirrored = MVR_ReloadMirrored(off);
    entity gun = MVR_DetachWeapon(off, id);
    if (!gun) return FALSE;
    gun.classname = id == IT_NAILGUN ? "mvr_held_nailgun" : "mvr_carried_weapon";
    MVR_HolsterEquip(!off, gun);
    if (carry) {
        self.mvr_carry_mirrored = mirrored;
        if (off) self.weaponflags |= MVR_FOREGRIP_CARRIED;
        else self.weaponflags2 |= MVR_FOREGRIP_CARRIED;
    }
    self.mvr_gripped_main = off ? id : 0;
    self.mvr_gripped_off = off ? 0 : id;
    self.mvr_hover_main = self.mvr_hover_off = 0;
    self.mvr_holster_used = 3;
    return TRUE;
}

// Resolve both hands before either can drop, stow or pick up the same item.
float(float off) MVR_TryHandOff =
{
    float id = off ? self.weapon2 : self.weapon;
    float otherId = off ? self.weapon : self.weapon2;
    float grip = off ? 2 : 8, otherGrip = off ? 8 : 2;
    if (!id || id == IT_NO_WEAPON || (otherId && otherId != IT_NO_WEAPON) ||
        !(self.vrbits0 & otherGrip) || self.health <= 0 || self.animcontroller.owner != self ||
        (self.customflags & CFL_WEAPONLOCK) || (self.vrbits0 & (131072 | 262144))) return FALSE;

    float hotspot = off ? self.mainhand_hotspot : self.offhand_hotspot;
    float retake = MVR_Carrying(off) && hotspot == MVR_CARRIED_GRIP && !(self.vrbits0 & (otherGrip*2));
    if (retake) {
        // A simultaneous grip and eject can catch the pistol magazine here.
        if (id == IT_SHOTGUN && (self.vrbits0 & MVR_SecondaryMask(off))) return FALSE;
        // A grip pressed during a slide or bolt pull still belongs to the part.
        entity holder = off ? self.mvr_offweapon : self;
        entity rifle = off ? self.nail_off : self.nail_main;
        if (holder.mvr_slide_grab || rifle.nail_pull || rifle.spiker_mag_grab ||
            self.knight_stroke || self.flak_stroke || self.rebar_pull) return FALSE;
    } else {
        if ((self.vrbits0 & grip) || !(self.vrbits0 & (grip*2)) || !cvar("vr_2h_handoff") ||
            !weaponanygrip(self, off)) return FALSE;
    }
    // A pump can be the support grip. A separate item in that hand cannot.
    if (self.nail_mag || self.mvr_mag || self.mvr_pistol_round[!off] || self.knight_mag[!off] ||
        self.knight_part || self.flak_held || self.rebar_bundle || self.mmml_held || self.gren_held ||
        (off ? self.mainhand_fgpulled : self.offhand_fgpulled)) return FALSE;
    return MVR_TransferWeapon(off, id, !retake);
}

void(float off) MVR_HolsterHand =
{
    float grip = off ? 2 : 8;
    float down = !!(self.vrbits0 & grip);
    float prev = !!(self.vrbits0 & (grip*2));
    float busy = !!(self.vrbits0 & (off ? 131072 : 262144));
    float hotspot = off ? self.offhand_hotspot : self.mainhand_hotspot;
    float slot = MVR_HolsterIndex(hotspot);
    float id = off ? self.weapon2 : self.weapon;
    float holding = id && id != IT_NO_WEAPON;
    float previousGrip = off ? self.mvr_gripped_off : self.mvr_gripped_main;
    if (off) self.mvr_gripped_off = down ? id : 0;
    else self.mvr_gripped_main = down ? id : 0;
    float oldhover = off ? self.mvr_hover_off : self.mvr_hover_main;
    float hover = 0;
    // A reload component or engine-held prop owns its grip until released.
    if ((self.mvr_mag && off != self.mvr_mag_off) || self.nail_mag || (self.knight_part && off == (self.knight_active > 0)) ||
        self.mvr_pistol_round[off] || MVR_SupportHoldingPart(off)) busy = TRUE;
    if (slot >= 0 && !busy && self.health > 0 && self.animcontroller.owner == self && !(self.customflags & CFL_WEAPONLOCK)) {
        entity stored = self.mvr_holsters[slot];
        float canStow = holding && !stored;
        float canDraw = !holding && stored && MVR_CanDrawWeapon(off, stored);
        if (canStow || canDraw) hover = slot+1;
        if (holding && hover) self.mvr_holster_used |= off ? 1 : 2;
        MVR_HolsterBuzz(off, hover, oldhover);
        if (canStow && !down && prev) {
            MVR_StowWeapon(off, slot, id);
        } else if (canDraw && down && !prev) {
            self.mvr_holsters[slot] = world;
            MVR_HolsterEquip(off, stored);
            sound(self, CHAN_AUTO, "vr/phys/grab_metal1.wav", 0.65, ATTN_NORM);
            MVR_SyncHolster(slot);
            self.mvr_holster_used |= off ? 1 : 2;
        }
    }
    // A closed fist crossing the carried handle should not pick up a
    // different weapon underneath it. Retaking requires a new grip above.
    float canReachFloor = slot < 0 && hotspot != MVR_CARRIED_GRIP;
    if (slot >= 0 && !holding) canReachFloor = !self.mvr_holsters[slot];
    if (canReachFloor && !busy && self.health > 0 && self.animcontroller.owner == self &&
        !(self.customflags & CFL_WEAPONLOCK)) {
        vector pos = off ? self.offhandpos : self.handpos;
        if (holding && id == previousGrip && id != IT_NAILGUN && !down && prev) {
            entity loose = off ? self.mvr_offweapon : spawn();
            if (!loose) return;
            pos = MVR_WeaponDropPose(off, loose);
            loose.weapon = id;
            loose.weaponmodel = off ? self.weaponmodel2 : self.weaponmodel;
            loose.frame = off ? self.weaponframe2 : self.weaponframe;
            if (id != IT_SHOTGUN || !loose.mvr_pistol_load_saved) {
                MVR_MoveGunLoad(id, self, loose);
                MVR_SetGunOwned(self, id, FALSE);
            }
            if (id == IT_SHOTGUN) loose.mvr_pistol_load_saved = TRUE;
            if (off) {
                self.weaponflags2 &~= MVR_FOREGRIP_CARRIED;
                self.mvr_offweapon = world;
                self.weapon2 = self.weaponframe2 = 0;
                self.weaponmodel2 = string_null;
            } else W_ChangeWeapon(IT_NO_WEAPON, TRUE);
            loose.avelocity = off ? self.offhandavel : self.handavel;
            MVR_PutWeaponDown(loose, pos);
            loose.velocity = off ? self.offhandvel : self.handvel;
            self.mvr_holster_used |= off ? 1 : 2;
        } else if (!holding && down && !(self.mvr_holster_used & (off ? 1 : 2)) &&
                   !(hotspot == 7 && !off && (self.mvr_offweapon || self.nail_off)) &&
                   !(off ? self.offhand_fgpulled : self.mainhand_fgpulled)) {
            entity candidate = world, best = world;
            float reach = 20;
            for (candidate = findradius(pos, 56); candidate; candidate = candidate.chain) {
                if (!MVR_IsLooseWeapon(candidate) || !MVR_CanPickUpLooseWeapon(off, candidate)) continue;
                vector center = modelcentre(candidate);
                // Either the handle or the body can be the part the hand reaches first.
                vector point = candidate.origin;
                if (vlen(point - pos) >= min(reach, vlen(center - pos)) ||
                    !MVR_TraceGrabPoint(pos, point, TRUE)) {
                    if (vlen(center - pos) >= reach || !MVR_TraceGrabPoint(pos, center, TRUE)) continue;
                }
                float dist = vlen(trace_endpos - pos);
                if (dist >= reach) continue;
                reach = dist;
                best = candidate;
            }
            if (best) {
                MVR_PickUpLooseWeapon(off, best);
                if (off) self.mvr_gripped_off = self.weapon2;
                else self.mvr_gripped_main = self.weapon;
                self.mvr_holster_used |= off ? 1 : 2;
            }
        }
    }
    // A second grip near a held handle can be a support grip (pistol cup).
    // Only pass palm-to-palm when the current holder is not squeezing.
    if (!off && !holding && !busy && !MVR_Carrying(TRUE) && self.animcontroller.owner == self &&
        !(self.customflags & CFL_WEAPONLOCK) && hotspot == 7 && down && !prev &&
        (self.mvr_offweapon || self.nail_off) && !(self.vrbits0 & 2) && !weaponanygrip(self, 1))
        MVR_TransferWeapon(TRUE, self.weapon2, FALSE);
    if (off) self.mvr_hover_off = hover;
    else self.mvr_hover_main = hover;
}

void() MVR_HolsterFrame =
{
    self.mvr_holster_used = 0;
    if (!(self.vrbits0 & MVR_TRACKED)) {
        self.weaponflags = self.weaponflags2 = 0;
        self.mvr_hover_main = self.mvr_hover_off = 0;
        return;
    }
    if (MVR_TryHandOff(FALSE)) return;
    if (MVR_TryHandOff(TRUE)) return;
    MVR_HolsterHand(FALSE);
    MVR_HolsterHand(TRUE);
}

void() MVR_ResetHolsters =
{
    self.weaponflags = self.weaponflags2 = 0;
    for (float i = 0; i < 6; i += 1) {
        if (self.mvr_holsters[i]) remove(self.mvr_holsters[i]);
        self.mvr_holsters[i] = world;
        MVR_SyncHolster(i);
    }
    if (self.mvr_offweapon) remove(self.mvr_offweapon);
    self.mvr_offweapon = world;
    self.mvr_hover_main = self.mvr_hover_off = self.mvr_holster_used = 0;
    self.weapon2 = self.weaponframe2 = 0;
    self.weaponmodel2 = string_null;
}

float(entity player, float id) MVR_WeaponStoredFor =
{
    entity saved = self;
    self = player;
    float result = MVR_WeaponStored(id);
    self = saved;
    return result;
}

// parms 17..42 are carried by the engine separately from Monolith's 16 parameters.
float parm17, parm18, parm19, parm20, parm21, parm22, parm23, parm24, parm25, parm26, parm27, parm28, parm29, parm30, parm31, parm32, parm33, parm34, parm35, parm36, parm37, parm38, parm39, parm40, parm41, parm42;

float(entity gun) MVR_HolsterCode =
{
    if (!gun) return 0;
    if (MVR_MeleeKind(gun.weapon)) return 9 + MVR_MeleeKind(gun.weapon);
    if (KnightWeapon(gun.weapon)) return 12+gun.weapon-WID_TRENCH;
    if (gun.spiker) return 9;
    if (gun == self.nail_main || gun == self.nail_off) return 4;
    return getWeapon(gun.weapon);
}

float(entity gun) MVR_HolsterLoadState =
{
    if (!gun) return 0;
    if (gun.weapon == IT_SHOTGUN && gun.mvr_pistol_load_saved)
        return 1024 + gun.pistol_ammo_count + 16*gun.mvr_pistol_phase + 64*gun.mvr_seated_rounds;
    if (gun.weapon != IT_NAILGUN && gun != self.nail_main && gun != self.nail_off) return 0;
    return gun.nail_rounds + 32*gun.nail_loaded + 64*gun.nail_ready + 128*gun.spiker_safe;
}

string(float id, float spiker) MVR_HolsterModel =
{
    if (id == IT_SHOTGUN) return "progs/v_mvrpistol.mdl";
    if (id == IT_SUPER_SHOTGUN) return "progs/v_mvrflak.mdl";
    if (id == IT_NAILGUN) return spiker ? "progs/v_spiker.mdl" : "progs/v_mvrnail.mdl";
    if (id == IT_SUPER_NAILGUN) return "progs/v_mvrrebar.mdl";
    if (id == IT_GRENADE_LAUNCHER) return "progs/v_mvrgren.mdl";
    if (id == IT_ROCKET_LAUNCHER) return "progs/v_mvrmmml.mdl";
    if (id == IT_LIGHTNING) return "progs/v_mvrinvoker.mdl";
    if (id == IT_AXE || MVR_MeleeKind(id)) return MVR_MeleeModel(MVR_MeleeKind(id));
    return weaponsclass[getWeapon(id)].model;
}

entity(float code, float state, float pose) MVR_RestoreHolstered =
{
    if (code < 1 || code > 14) return world;
    entity gun = spawn();
    gun.owner = self;
    gun.classname = "mvr_holstered_weapon";
    gun.spiker = code == 9;
    gun.weapon = code >= 12 ? WID_TRENCH+code-12 : code == 10 ? WID_MACE : code == 11 ? WID_GREATSWORD : gun.spiker ? IT_NAILGUN : weaponsclass[code].id;
    gun.weaponmodel = MVR_HolsterModel(gun.weapon,gun.spiker);
    gun.frame = pose;
    gun.nail_rounds = state & 31;
    gun.nail_loaded = !!(state & 32);
    gun.nail_ready = !!(state & 64);
    gun.spiker_safe = !!(state & 128);
    if (gun.weapon == IT_SHOTGUN && (state & 1024)) {
        gun.mvr_pistol_load_saved = TRUE;
        gun.pistol_ammo_count = state & 15;
        gun.mvr_pistol_phase = floor(state/16) & 3;
        gun.mvr_seated_rounds = floor(state/64) & 15;
    } else if (gun.weapon != IT_NAILGUN && !MVR_MeleeKind(gun.weapon) && !KnightWeapon(gun.weapon)) self.items |= gun.weapon;
    return gun;
}

// The engine carries extended parameters up to parm56 between maps.
float parm50, parm51, parm52, parm53, parm54, parm55;

void() MVR_SaveHolsterParms =
{
    parm50 = self.flak_tube + 16*self.flak_chamber + 64*self.flak_rack;
    parm51 = self.rebar_rounds + 8*self.rebar_live;
    parm52 = self.gren_loaded;
    parm53 = self.mmml_loaded;
    parm55 = self.mvr_received_pistol_ammo;
    parm54 = self.mvr_pistol_reserve;
    if (self.mvr_mag) parm54 += self.mvr_mag.count;
    if (self.mvr_pistol_round[0]) parm54++;
    if (self.mvr_pistol_round[1]) parm54++;
    if (self.mvr_slide_back) MVR_FeedPistol(self);
    if (self.mvr_offweapon && self.mvr_offweapon.mvr_slide_back)
        MVR_FeedPistol(self.mvr_offweapon);
    parm17 = MVR_HolsterCode(self.mvr_holsters[0]);
    parm24 = MVR_HolsterLoadState(self.mvr_holsters[0]);
    parm33 = self.mvr_holsters[0] ? self.mvr_holsters[0].frame : 0;
    parm18 = MVR_HolsterCode(self.mvr_holsters[1]);
    parm25 = MVR_HolsterLoadState(self.mvr_holsters[1]);
    parm34 = self.mvr_holsters[1] ? self.mvr_holsters[1].frame : 0;
    parm19 = MVR_HolsterCode(self.mvr_holsters[2]);
    parm26 = MVR_HolsterLoadState(self.mvr_holsters[2]);
    parm35 = self.mvr_holsters[2] ? self.mvr_holsters[2].frame : 0;
    parm20 = MVR_HolsterCode(self.mvr_holsters[3]);
    parm27 = MVR_HolsterLoadState(self.mvr_holsters[3]);
    parm36 = self.mvr_holsters[3] ? self.mvr_holsters[3].frame : 0;
    parm21 = MVR_HolsterCode(self.mvr_holsters[4]);
    parm28 = MVR_HolsterLoadState(self.mvr_holsters[4]);
    parm37 = self.mvr_holsters[4] ? self.mvr_holsters[4].frame : 0;
    parm22 = MVR_HolsterCode(self.mvr_holsters[5]);
    parm29 = MVR_HolsterLoadState(self.mvr_holsters[5]);
    parm38 = self.mvr_holsters[5] ? self.mvr_holsters[5].frame : 0;
    entity off = self.nail_off ? self.nail_off : self.mvr_offweapon;
    parm23 = MVR_HolsterCode(off);
    parm30 = MVR_HolsterLoadState(off);
    parm39 = off ? off.frame : 0;
    parm31 = MVR_HolsterLoadState(self.nail_main);
    parm40 = self.nail_main ? MVR_HolsterCode(self.nail_main) : 0;
    parm41 = self.pistol_ammo_count + 16*self.mvr_pistol_phase + 64*self.mvr_seated_rounds;
    parm42 = 1; // distinguishes old saves with no pistol state
}

void() MVR_NewHolsterParms =
{
    parm50 = parm51 = parm52 = parm53 = parm54 = parm55 = 0;
    parm17 = 0;
    parm18 = 0;
    parm19 = 0;
    parm20 = 0;
    parm21 = 0;
    parm22 = 0;
    parm23 = 0;
    parm24 = 0;
    parm25 = 0;
    parm26 = 0;
    parm27 = 0;
    parm28 = 0;
    parm29 = 0;
    parm30 = 0;
    parm31 = 0;
    parm32 = 0;
    parm33 = 0;
    parm34 = 0;
    parm35 = 0;
    parm36 = 0;
    parm37 = 0;
    parm38 = 0;
    parm39 = 0;
    parm40 = 0;
    parm41 = 0;
    parm42 = 0;
}

void() MVR_RestoreHolsterParms =
{
    self.flak_tube = parm50 & 15;
    self.flak_chamber = floor(parm50/16) & 3;
    self.flak_rack = floor(parm50/64);
    self.rebar_rounds = parm51 & 7;
    self.rebar_live = floor(parm51/8);
    self.gren_loaded = parm52;
    self.mmml_loaded = parm53;
    self.mvr_pistol_reserve = parm54;
    self.mvr_received_pistol_ammo = parm55;
    self.mvr_holsters[0] = MVR_RestoreHolstered(parm17,parm24,parm33);
    MVR_SyncHolster(0);
    self.mvr_holsters[1] = MVR_RestoreHolstered(parm18,parm25,parm34);
    MVR_SyncHolster(1);
    self.mvr_holsters[2] = MVR_RestoreHolstered(parm19,parm26,parm35);
    MVR_SyncHolster(2);
    self.mvr_holsters[3] = MVR_RestoreHolstered(parm20,parm27,parm36);
    MVR_SyncHolster(3);
    self.mvr_holsters[4] = MVR_RestoreHolstered(parm21,parm28,parm37);
    MVR_SyncHolster(4);
    self.mvr_holsters[5] = MVR_RestoreHolstered(parm22,parm29,parm38);
    MVR_SyncHolster(5);
    entity off = MVR_RestoreHolstered(parm23,parm30,parm39);
    if (off) MVR_HolsterEquip(TRUE,off);
    self.nail_main = MVR_RestoreHolstered(parm40,parm31,0);
    if (self.nail_main) {
        self.nail_main.classname = "mvr_held_nailgun";
        self.items |= IT_NAILGUN;
    } else if (MVR_WeaponStored(IT_NAILGUN)) self.items &~= IT_NAILGUN;
    if (parm42) {
        self.pistol_ammo_count = parm41 & 15;
        self.mvr_pistol_phase = floor(parm41/16) & 3;
        self.mvr_seated_rounds = floor(parm41/64);
    }
}

void(float off) MVR_GrabMelee =
{
    float grip = off ? 2 : 8;
    if (!(self.vrbits0 & grip) || (self.vrbits0 & (2*grip))) return;
    if (self.mvr_holster_used & (off ? 1 : 2)) return;
    if (self.vrbits0 & (off ? 131072 : 262144)) return;
    if (off ? self.weapon2 : self.weapon != IT_NO_WEAPON) return;
    if (self.nail_mag || (self.mvr_mag && off != self.mvr_mag_off) || self.mvr_pistol_round[off] || MVR_SupportHoldingPart(off)) return;
    vector pos = off ? self.offhandpos : self.handpos;
    entity drop = world, best = world;
    float reach = 12;
    while ((drop = find(drop, classname, "mvr_melee_pickup"))) {
        if (drop.solid != SOLID_TRIGGER) continue;
        float dist = vlen(drop.origin - pos);
        if (dist >= reach || (self.melee_owned & drop.melee_kind)) continue;
        traceline(pos, drop.origin, TRUE, self);
        if (trace_fraction < 1) continue;
        best = drop;
        reach = dist;
    }
    if (!best) return;
    self.melee_owned |= best.melee_kind;
    best.weapon = best.melee_kind == MVR_MACE ? WID_MACE : WID_GREATSWORD;
    best.weaponmodel = MVR_MeleeModel(best.melee_kind);
    best.classname = "mvr_carried_melee";
    best.owner = self;
    best.touch = SUB_Null;
    best.solid = SOLID_NOT;
    best.movetype = MOVETYPE_NONE;
    best.modelindex = 0;
    best.model = string_null;
    MVR_HolsterEquip(off, best);
    sound(self, CHAN_ITEM, "weapons/pkup.wav", 1, ATTN_NORM);
}

void() MVR_MeleeHands =
{
    if (!(self.vrbits0 & MVR_TRACKED) || self.health <= 0 ||
        self.animcontroller.owner != self || (self.customflags & CFL_WEAPONLOCK)) return;
    MVR_GrabMelee(FALSE);
    MVR_GrabMelee(TRUE);
    entity off = self.mvr_offweapon;
    if (off && (off.weapon == IT_AXE || MVR_MeleeKind(off.weapon)))
        MVR_MeleeSwing(off, MVR_MeleeKind(off.weapon), self.offhandpos, self.offmuzzlepos);
}
