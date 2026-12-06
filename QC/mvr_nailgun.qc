// A gun keeps its own magazine and charge state even while lying on the floor.

.float spiker, spiker_safe, nail_loaded, nail_ready, nail_rounds, nail_start, nail_pull, nail_full;

string(entity gun) MVR_NailModel =
{
    if (!gun.spiker) return "progs/v_mvrnail.mdl";
    return "progs/v_spiker.mdl";
}


.float vr_rigid;
.vector handvel, offhandvel, handavel, offhandavel;
.vector mvr_held_ammo_forward, mvr_held_ammo_up, mvr_held_ammo_spin;
void(entity shooter, float hand) weaponfired = #0;
.float nail_eject, nail_trigger, nail_nextshot;
.vector offhandrot, offmuzzlepos, offshotrot;
.float mainhand_hotspot, weaponframe2, weapon2;
.string weaponmodel2;

void(entity gun, vector pos) MVR_PutNailDown =
{
    gun.owner = world;
    gun.weapon = IT_NAILGUN;
    gun.classname = "mvr_loose_nailgun";
    gun.nail_pull = gun.nail_full = 0;
    if (gun.spiker) gun.frame = gun.spiker_safe ? (gun.nail_loaded ? 0 : 1) : (gun.nail_loaded ? 2 : 14);
    else gun.frame = gun.nail_loaded ? 0 : 6;
    gun.flags &~= FL_ONGROUND;
    gun.groundentity = world;
    gun.vr_rigid = TRUE;
    gun.velocity = gun.avelocity = '0 0 0';
    gun.movetype = MOVETYPE_TOSS;
    gun.solid = SOLID_TRIGGER;
    setmodel(gun, MVR_NailModel(gun));
    setsize(gun, '-4 -4 -6', '4 4 5');
    setorigin(gun, pos);
}

void(entity gun, vector pos) MVR_SpawnSpiker =
{
    gun.spiker = TRUE;
    gun.spiker_safe = gun.nail_loaded = TRUE;
    gun.nail_ready = FALSE;
    gun.nail_rounds = 30;
    MVR_PutNailDown(gun, pos);
}

void() weapon_spiker = { MVR_SpawnSpiker(self, self.origin); }

void() MVR_SplitNailguns =
{
    makevectors(other.angles);
    vector side = v_right;
    float remaining = self.ammo_nails;
    entity pickup = self, player = other;
    for (float i = -1; i <= 1; i += 2) {
        entity gun = spawn();
        gun.nail_rounds = min(30, i < 0 ? ceil(remaining / 2) : remaining);
        remaining -= gun.nail_rounds;
        gun.nail_loaded = gun.nail_ready = gun.nail_rounds > 0;
        MVR_PutNailDown(gun, self.origin + '0 0 12');
        gun.velocity = side * (60*i) + '0 0 65';
        if (i < 0 && player.mvr_grabbing_weapon) {
            self = player;
            if (MVR_CanPickUpLooseWeapon(self.mvr_grabbing_offhand, gun))
                MVR_PickUpLooseWeapon(self.mvr_grabbing_offhand, gun);
            self = pickup;
        }
    }
    other.ammo_nails = min(MAX_AMMO_NAILS, other.ammo_nails + remaining);
    self.solid = SOLID_NOT;
    ItemTouched();
}

void() MVR_ResetNails =
{
    if (self.nail_main) MVR_PutNailDown(self.nail_main,self.handpos);
    if (self.nail_off) MVR_PutNailDown(self.nail_off,self.offhandpos);
    if (self.nail_mag) {
        self.ammo_nails += self.nail_mag.nail_rounds;
        remove(self.nail_mag);
    }
    self.nail_mag = self.nail_main = self.nail_off = world;
    self.weaponmodel2 = string_null;
    self.weaponframe2 = self.weapon2 = 0;
}

void(entity part, vector grip_angles) MVR_SwingHeldAmmo =
{
    makevectors(grip_angles);
    vector forward = part.mvr_held_ammo_forward;
    vector up = part.mvr_held_ammo_up;
    vector right = CrossProduct(forward, up);

    // Work in world axes so the spring can follow a wrist turn through vertical.
    vector error_axis = 0.5 * (CrossProduct(forward, v_forward) +
        CrossProduct(right, v_right) + CrossProduct(up, v_up));
    float sine = vlen(error_axis);
    float cosine = 0.5 * (forward*v_forward + right*v_right + up*v_up - 1);
    if (forward == '0 0 0' || (sine < 0.001 && cosine < 0)) {
        // Initialize on pickup or align directly at an ambiguous half turn.
        part.mvr_held_ammo_forward = v_forward;
        part.mvr_held_ammo_up = v_up;
        part.mvr_held_ammo_spin = '0 0 0';
        part.angles = grip_angles;
        part.angles_x = -grip_angles_x;
        return;
    }

    vector error = '0 0 0';
    if (sine >= 0.001)
        error = normalize(error_axis) * vectoyaw2([cosine, sine, 0]);
    // Damped spring around the grip, with angular velocity in degrees per second.
    float dt = min(frametime, 0.05);
    vector spin = (part.mvr_held_ammo_spin + error * (180 * dt)) * (1 / (1 + 18 * dt));
    float speed = vlen(spin);
    if (speed <= 0) return;
    vector axis = normalize(spin);
    part.mvr_held_ammo_spin = spin;
    part.mvr_held_ammo_forward = forward = normalize(rotateVectorAround(forward, axis, speed * dt));
    part.mvr_held_ammo_up = up = normalize(rotateVectorAround(up, axis, speed * dt));

    vector model_angles = vectoangles2(forward);
    makevectors([-model_angles_x, model_angles_y, 0]);
    model_angles_z = vectoyaw2([up*v_up, up*v_right, 0]);
    // Keep the transmitted Euler angles continuous across the vertical pose.
    vector alternate = [180 - model_angles_x, model_angles_y + 180, model_angles_z + 180];
    if (vlensqr(normalizeAngles180(alternate - part.angles)) <
        vlensqr(normalizeAngles180(model_angles - part.angles)))
        model_angles = alternate;
    part.angles = normalizeAngles180(model_angles);
}

void(entity mag, vector throw_velocity, vector spin) MVR_DropNailMag =
{
    mag.classname = "mvr_loose_nailmag";
    mag.owner = world;
    mag.movetype = MOVETYPE_TOSS;
    mag.solid = SOLID_TRIGGER;
    mag.vr_rigid = TRUE;
    mag.velocity = throw_velocity;
    mag.avelocity = '0 0 0';
    mag.vr_spin = spin;
    if (mag.spiker) setsize(mag, '-2.3 -0.8 -2.7', '3.3 0.8 6');
    else setsize(mag, '-3.7 -1.4 -6.1', '3.5 1.5 2.9');
    mag.think = SUB_Remove;
    mag.nextthink = time + (mag.nail_rounds ? 120 : 4);
}

void() MVR_LiveNailTouch =
{
    if (other.classname != "player" || other.health <= 0 || other.ammo_nails >= MAX_AMMO_NAILS || time < self.attack_finished) return;
    other.ammo_nails++;
    sound(other, CHAN_ITEM, "weapons/lock4.wav", 1, ATTN_NORM);
    remove(self);
}

void(vector pos, vector vel) MVR_EjectSpikerNail =
{
    entity nail = spawn();
    nail.classname = "mvr_live_nail";
    nail.flags |= FL_ITEM;
    nail.touch = MVR_LiveNailTouch;
    nail.movetype = MOVETYPE_TOSS;
    nail.solid = SOLID_TRIGGER;
    nail.vr_rigid = TRUE;
    nail.velocity = vel;
    nail.attack_finished = time + 0.35;
    setmodel(nail, "progs/spike.mdl");
    setsize(nail, '-1 -1 -1', '1 1 1');
    setorigin(nail, pos);
}

entity(float off) MVR_NailMagGun =
{
    // off identifies the magazine hand. Its gun is in the other hand.
    if (off) {
        if (self.weapon == IT_NAILGUN && !self.weapon2 && !self.nail_off && !self.mvr_offweapon)
            return self.nail_main;
    } else if (self.weapon == IT_NO_WEAPON && self.weapon2 == IT_NAILGUN) {
        return self.nail_off;
    }
    return world;
}

void(entity mag, entity gun, vector palm) MVR_HoldNailMag =
{
    self.nail_mag = mag;
    mag.classname = "mvr_held_nailmag";
    mag.owner = gun;
    mag.movetype = MOVETYPE_NONE;
    mag.solid = SOLID_NOT;
    mag.vr_rigid = FALSE;
    mag.flags &~= FL_ONGROUND;
    mag.velocity = mag.avelocity = mag.vr_spin = '0 0 0';
    mag.mvr_held_ammo_forward = '0 0 0';
    mag.nextthink = 0;
    setorigin(mag, palm);
}

void(float off) MVR_NailHand =
{
    entity gun = off ? self.nail_off : self.nail_main;
    vector pos = off ? self.offhandpos : self.handpos;
    vector rot = off ? self.offhandrot : self.handrot;
    vector support = off ? self.handpos : self.offhandpos;
    float grip = off ? 2 : 8;
    float busy = off ? 131072 : 262144;
    float fire = off ? self.button3 : self.button0;
    float helper = off ? self.button0 : self.button3;
    float eject = !!(self.vrbits0 & (off ? 524288 : 1048576));
    if (!(self.mvr_holster_used & (off ? 1 : 2)) && !(self.vrbits0 & busy) && !self.nail_mag) {
        if (gun && (off || self.weapon == IT_NAILGUN) && !(self.vrbits0 & grip) && (self.vrbits0 & (grip*2))) {
            MVR_PutNailDown(gun,pos);
            gun.angles = rot;
            gun.velocity = off ? self.offhandvel : self.handvel;
            gun.avelocity = off ? self.offhandavel : self.handavel;
            if (off) {
                self.nail_off = world;
                // Older saves can have an inventory bit for the off-hand gun.
                if (!self.nail_main) self.items &~= IT_NAILGUN;
                self.weaponmodel2 = string_null;
                self.weapon2 = self.weaponframe2 = 0;
            } else {
                self.nail_main = world;
                self.items &~= IT_NAILGUN;
                W_ChangeWeapon(IT_NO_WEAPON,FALSE);
            }
            return;
        }
    }
    if (!gun || (!off && self.weapon != IT_NAILGUN)) return;
    makevectors(rot);
    vector delta = support-pos;
    float available = off ? self.weapon == IT_NO_WEAPON : !self.nail_off && !self.mvr_offweapon;
    available = available && !(self.vrbits0 & (off ? 262144 : 131072)) &&
        !self.mvr_pistol_round[!off];
    if (gun.spiker && eject && !gun.nail_eject) {
        gun.spiker_safe = !gun.spiker_safe;
        if (gun.spiker_safe) centerprint(self, "Spiker safety on");
        else centerprint(self, "Spiker safety off");
    }
    float model_factor = gun.spiker ? 0.70 : 0.65;
    vector handle = gun.spiker ? v_forward*7.68 + v_right*(off ? -1.8 : 1.8) + v_up*4.72 : v_forward*10+v_up*6;
    float bolt_distance = vlen(delta-model_factor*handle);
    float mag_distance = vlen(delta-model_factor*(v_forward*8-v_up*2));
    float magselect = gun.spiker && available && helper && !gun.nail_trigger &&
                      gun.nail_loaded && !gun.nail_pull && mag_distance < 4 && mag_distance < bolt_distance;
    if ((magselect || (!gun.spiker && eject && !gun.nail_eject)) && gun.nail_loaded) {
        entity spent = spawn();
        setmodel(spent,gun.spiker ? "progs/spikermag.mdl" : "progs/mvr_nailmag.mdl");
        spent.spiker = gun.spiker;
        // The total includes the chambered nail, which stays in the Spiker.
        spent.nail_rounds = gun.nail_rounds - (gun.spiker && gun.nail_ready);
        spent.angles = rot;
        spent.angles_x = -rot_x;
        setorigin(spent, pos+model_factor*(v_forward*(gun.spiker ? 8 : 13)-v_up*(gun.spiker ? 2 : 4)));
        MVR_DropNailMag(spent, off ? self.offhandvel : self.handvel, off ? self.offhandavel : self.handavel);
        gun.nail_loaded = FALSE;
        if (!gun.spiker) gun.nail_ready = FALSE;
        gun.nail_rounds = gun.nail_ready;
    }
    gun.nail_eject = eject;
    float progress = 0;
    float grasp = !!(self.vrbits0 & (off ? 8 : 2));
    float pouch = (off ? self.mainhand_hotspot : self.offhand_hotspot) == 12;
    if (available) {
        if (self.nail_mag && self.nail_mag.owner == gun) {
            setorigin(self.nail_mag, support);
            if (!gun.nail_loaded && grasp && vlen(delta-model_factor*(v_forward*(gun.spiker ? 8 : 13)-v_up*(gun.spiker ? 2 : 3))) < 5) {
                gun.nail_loaded = TRUE;
                gun.nail_rounds += self.nail_mag.nail_rounds;
                remove(self.nail_mag);
                self.nail_mag = world;
            } else if (!grasp) {
                if (pouch) {
                    self.ammo_nails += self.nail_mag.nail_rounds;
                    remove(self.nail_mag);
                } else {
                    MVR_DropNailMag(self.nail_mag, off ? self.handvel : self.offhandvel,
                        off ? self.handavel : self.offhandavel);
                }
                self.nail_mag = world;
            }
        } else if (!self.nail_mag && grasp && !(self.vrbits0 & (off ? 16 : 4)) && pouch && self.ammo_nails > 0) {
            entity mag = spawn();
            mag.spiker = gun.spiker;
            mag.nail_rounds = min(30,self.ammo_nails);
            self.ammo_nails -= mag.nail_rounds;
            setmodel(mag,gun.spiker ? "progs/spikermag.mdl" : "progs/mvr_nailmag.mdl");
            MVR_HoldNailMag(mag, gun, support);
        } else if (!self.nail_mag && grasp && !(self.vrbits0 & (off ? 16 : 4))) {
            entity closest = world;
            float nearest = 7;
            for (entity mag = world; (mag = find(mag, classname, "mvr_loose_nailmag"));) {
                float distance = vlen(mag.origin-support);
                if (!mag.fg_state && mag.spiker == gun.spiker && mag.nail_rounds && distance < nearest) {
                    nearest = distance;
                    closest = mag;
                }
            }
            if (closest) MVR_HoldNailMag(closest, gun, support);
        }
    }
    if (available && (gun.spiker ? !gun.spiker_safe && !self.nail_mag : gun.nail_loaded)) {
        float along = delta*v_forward;
        // Let a held trigger catch the bolt as the support hand reaches it.
        // Keep the original pull origin until release.
        float catch_bolt = gun.spiker ? !gun.nail_pull && bolt_distance <= mag_distance : !gun.nail_trigger;
        if (helper && catch_bolt && !magselect && bolt_distance < (gun.spiker ? 6 : 5)) {
            gun.nail_pull = TRUE;
            gun.nail_full = FALSE;
            gun.nail_start = along;
        }
        if (gun.nail_pull) {
            progress = min(1,max(0,(gun.nail_start-along)/(2.8*model_factor)));
            if (progress == 1 && !gun.nail_full) {
                gun.nail_full = TRUE;
                if (gun.spiker && gun.nail_ready) {
                    gun.nail_ready = FALSE;
                    gun.nail_rounds--;
                    MVR_EjectSpikerNail(pos + model_factor*handle, v_right*(off ? -36 : 36) + v_up*45);
                }
                if (helper) sound(self, CHAN_ITEM, "vr/bolt_pull.wav", 0.8, ATTN_NORM);
            }
            if (!helper) {
                if (gun.nail_full) {
                    if (!gun.spiker || (gun.nail_loaded && gun.nail_rounds > 0)) gun.nail_ready = TRUE;
                    sound(self, CHAN_ITEM, "vr/bolt_release.wav", 0.9, ATTN_NORM);
                }
                gun.nail_pull = progress = 0;
            }
        }
    } else gun.nail_pull = 0;
    gun.nail_trigger = helper;
    gun.frame = (gun.nail_loaded ? 0 : 6) + floor(progress*5+.5);
    if (gun.spiker) {
        gun.frame = gun.spiker_safe ? (gun.nail_loaded ? 0 : 1) :
            (gun.nail_loaded ? 8 : 14) + floor(progress*5+.5);
        if (off) self.weaponmodel2 = MVR_NailModel(gun);
        else self.weaponmodel = MVR_NailModel(gun);
    }
    if (fire && !gun.mvr_held_gun_trigger && !gun.spiker_safe && !gun.nail_pull &&
        (!gun.nail_ready || !gun.nail_rounds)) MVR_DryFire(TRUE);
    gun.mvr_held_gun_trigger = fire;
    if (fire && !gun.spiker_safe && gun.nail_ready && gun.nail_rounds && !gun.nail_pull && time >= gun.nail_nextshot) {
        gun.nail_nextshot = time + (gun.spiker ? .20 : .15);
        gun.nail_rounds--;
        if (!gun.nail_rounds) gun.nail_ready = FALSE;
        SuperDamageSound();
        W_FireNailShot(off ? -1 : 0, gun.spiker ? 24 : 9);
        weaponfired(self, off ? 0 : 1);
        self.show_hostile = time+1;
    }
    if (gun.spiker && !gun.nail_pull && gun.nail_loaded && !gun.spiker_safe && gun.nail_nextshot > time) {
        // The Blender firing pose leads into bolt travel, feed and return.
        float phase = floor(max(0, .20 - (gun.nail_nextshot-time)) * 25);
        gun.frame = phase == 0 ? 7 : min(6, 2 + phase);
    }
    if (self.nail_mag && self.nail_mag.owner == gun)
        MVR_SwingHeldAmmo(self.nail_mag, off ? self.handrot : self.offhandrot);
    if (off) self.weaponframe2 = gun.frame;
    else { self.weaponframe = gun.frame; self.currentammo = gun.nail_rounds; }
}

void() MVR_NailFrame =
{
    if (!(self.vrbits0 & MVR_TRACKED)) return;
    if ((self.items & IT_NAILGUN) && !self.nail_main && !MVR_WeaponStored(IT_NAILGUN)) {
        // Inventory restored from level parameters or a pre-conversion save.
        self.nail_main = spawn();
        self.nail_main.owner = self;
        self.nail_main.weapon = IT_NAILGUN;
        self.nail_main.classname = "mvr_held_nailgun";
        if (self.weapon == IT_NAILGUN) W_ChangeWeapon(IT_NAILGUN,TRUE);
    }
    if (self.nail_mag && ((self.nail_mag.owner == self.nail_main && self.weapon != IT_NAILGUN) ||
                          (self.nail_mag.owner == self.nail_off && self.weapon != IT_NO_WEAPON))) {
        self.ammo_nails += self.nail_mag.nail_rounds;
        remove(self.nail_mag);
        self.nail_mag = world;
    }
    MVR_NailHand(FALSE);
    MVR_NailHand(TRUE);
}
