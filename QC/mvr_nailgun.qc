// A gun keeps its own magazine and charge state even while lying on the floor.

.float spiker, spiker_safe, nail_loaded, nail_ready, nail_rounds, nail_start, nail_pull, nail_full;

string(entity gun) MVR_NailModel =
{
    if (!gun.spiker) return "progs/v_mvrnail.mdl";
    return "progs/v_spiker.mdl";
}


.float vr_rigid;
.vector handvel, offhandvel, handavel, offhandavel;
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
    if (gun.spiker) gun.frame = !gun.nail_loaded ? 1 : gun.spiker_safe ? 0 : 2;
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
    gun.nail_loaded = gun.nail_ready = TRUE;
    gun.nail_rounds = 30;
    MVR_PutNailDown(gun, pos);
}

void() weapon_spiker = { MVR_SpawnSpiker(self, self.origin); }

void() MVR_SplitNailguns =
{
    makevectors(other.angles);
    vector side = v_right;
    float remaining = self.ammo_nails;
    for (float i = -1; i <= 1; i += 2) {
        entity gun = spawn();
        gun.nail_rounds = min(30, i < 0 ? ceil(remaining / 2) : remaining);
        remaining -= gun.nail_rounds;
        gun.nail_loaded = gun.nail_ready = gun.nail_rounds > 0;
        MVR_PutNailDown(gun, self.origin + '0 0 12');
        gun.velocity = side * (60*i) + '0 0 65';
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

entity(vector pos) MVR_FindNailgun =
{
    entity best = world, gun = world;
    float reach = 12;
    while ((gun = find(gun,classname,"mvr_loose_nailgun"))) {
        float dist = vlen(pos-gun.origin);
        if (dist < reach) { best = gun; reach = dist; }
    }
    return best;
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
                self.weaponmodel2 = string_null;
                self.weapon2 = self.weaponframe2 = 0;
            } else {
                self.nail_main = world;
                self.items &~= IT_NAILGUN;
                W_ChangeWeapon(IT_NO_WEAPON,FALSE);
            }
            return;
        }
        if (!gun && (self.vrbits0 & grip) && !(self.vrbits0 & (grip*2))) {
            gun = MVR_FindNailgun(pos);
            if (!gun) return;
            if (!off) {
                if (self.weapon != IT_NO_WEAPON) return;
                self.items |= IT_NAILGUN;
                self.mvr_drawing = TRUE;
                float changed = W_ChangeWeapon(IT_NAILGUN,FALSE);
                self.mvr_drawing = FALSE;
                if (changed != WEAPONSTAT_AVAILABLE) {
                    self.items &~= IT_NAILGUN;
                    return;
                }
                self.nail_main = gun;
            } else {
                if (self.mvr_offweapon) return;
                self.nail_off = gun;
                self.weapon2 = IT_NAILGUN;
                self.weaponmodel2 = "progs/v_mvrnail.mdl";
            }
            gun.classname = "mvr_held_nailgun";
            gun.owner = self;
            gun.solid = SOLID_NOT;
            gun.movetype = MOVETYPE_NONE;
            gun.vr_rigid = FALSE;
            gun.flags &~= FL_ONGROUND;
            gun.velocity = gun.avelocity = '0 0 0';
            gun.model = string_null;
            gun.modelindex = 0;
        }
    }
    if (!gun || (!off && self.weapon != IT_NAILGUN)) return;
    makevectors(rot);
    vector delta = support-pos;
    float available = off ? self.weapon == IT_NO_WEAPON : !self.nail_off && !self.mvr_offweapon;
    available = available && !(self.vrbits0 & (off ? 262144 : 131072));
    if (gun.spiker && eject && !gun.nail_eject) {
        gun.spiker_safe = !gun.spiker_safe;
        if (gun.spiker_safe) centerprint(self, "Spiker safety on");
        else centerprint(self, "Spiker safety off");
    }
    float model_factor = gun.spiker ? 0.70 : 0.65;
    float magselect = gun.spiker && available && helper && !gun.nail_trigger &&
                      vlen(delta-model_factor*(v_forward*8-v_up*2)) < 4;
    if ((magselect || (!gun.spiker && eject && !gun.nail_eject)) && gun.nail_loaded) {
        entity spent = spawn();
        setmodel(spent,gun.spiker ? "progs/spikermag.mdl" : "progs/mvr_nailmag.mdl");
        setorigin(spent,pos+model_factor*(v_forward*(gun.spiker ? 8 : 13)-v_up*(gun.spiker ? 2 : 4)));
        spent.classname = "mvr_loose_nailmag";
        spent.spiker = gun.spiker;
        spent.nail_rounds = gun.nail_rounds;
        spent.movetype = MOVETYPE_TOSS;
        spent.think = SUB_Remove;
        spent.nextthink = time+(spent.nail_rounds ? 120 : 4);
        gun.nail_ready = gun.nail_loaded = gun.nail_rounds = 0;
    }
    gun.nail_eject = eject;
    float progress = 0;
    float grasp = !!(self.vrbits0 & (off ? 8 : 2));
    float pouch = (off ? self.mainhand_hotspot : self.offhand_hotspot) == 12;
    if (available) {
        if (self.nail_mag && self.nail_mag.owner == gun) {
            setorigin(self.nail_mag,support);
            if (!gun.nail_loaded && grasp && vlen(delta-model_factor*(v_forward*(gun.spiker ? 8 : 13)-v_up*(gun.spiker ? 2 : 3))) < 5) {
                gun.nail_loaded = TRUE;
                gun.nail_rounds = self.nail_mag.nail_rounds;
                remove(self.nail_mag);
                self.nail_mag = world;
            } else if (!grasp) {
                if (pouch) {
                    self.ammo_nails += self.nail_mag.nail_rounds;
                    remove(self.nail_mag);
                } else {
                    self.nail_mag.classname = "mvr_loose_nailmag";
                    self.nail_mag.owner = world;
                    self.nail_mag.movetype = MOVETYPE_TOSS;
                    self.nail_mag.think = SUB_Remove;
                    self.nail_mag.nextthink = time+120;
                }
                self.nail_mag = world;
            }
        } else if (!self.nail_mag && grasp && !(self.vrbits0 & (off ? 16 : 4)) && pouch && self.ammo_nails > 0) {
            self.nail_mag = spawn();
            self.nail_mag.owner = gun;
            self.nail_mag.spiker = gun.spiker;
            self.nail_mag.nail_rounds = min(30,self.ammo_nails);
            self.ammo_nails -= self.nail_mag.nail_rounds;
            setmodel(self.nail_mag,gun.spiker ? "progs/spikermag.mdl" : "progs/mvr_nailmag.mdl");
            setorigin(self.nail_mag,support);
        } else if (!self.nail_mag && grasp && !(self.vrbits0 & (off ? 16 : 4))) {
            entity mag = world;
            float nearest = 7;
            while ((mag = find(mag,classname,"mvr_loose_nailmag"))) {
                float distance = vlen(mag.origin-support);
                if (mag.spiker == gun.spiker && mag.nail_rounds && distance < nearest) {
                    nearest = distance;
                    self.nail_mag = mag;
                }
            }
            if (self.nail_mag) {
                self.nail_mag.classname = "mvr_held_nailmag";
                self.nail_mag.owner = gun;
                self.nail_mag.movetype = MOVETYPE_NONE;
                self.nail_mag.velocity = self.nail_mag.avelocity = '0 0 0';
                self.nail_mag.nextthink = 0;
                setorigin(self.nail_mag,support);
            }
        }
    }
    if (gun.spiker) {
        if (available && !gun.spiker_safe && helper && !gun.nail_trigger && !magselect)
            gun.nail_ready = gun.nail_loaded;
    } else if (available && gun.nail_loaded) {
        float along = delta*v_forward;
        if (helper && !gun.nail_trigger && vlen(delta-model_factor*(v_forward*10+v_up*6)) < 5) {
            gun.nail_pull = TRUE;
            gun.nail_full = FALSE;
            gun.nail_start = along;
        }
        if (gun.nail_pull) {
            progress = min(1,max(0,(gun.nail_start-along)/(2.8*model_factor)));
            if (progress == 1) gun.nail_full = TRUE;
            if (!helper) {
                if (gun.nail_full) gun.nail_ready = TRUE;
                gun.nail_pull = progress = 0;
            }
        }
    } else gun.nail_pull = 0;
    gun.nail_trigger = helper;
    gun.frame = (gun.nail_loaded ? 0 : 6) + floor(progress*5+.5);
    if (gun.spiker) {
        gun.frame = gun.nail_loaded ? (gun.spiker_safe ? 0 : 2) : 1;
        if (off) self.weaponmodel2 = MVR_NailModel(gun);
        else self.weaponmodel = MVR_NailModel(gun);
    }
    if (fire && !gun.spiker_safe && gun.nail_ready && gun.nail_rounds && !gun.nail_pull && time >= gun.nail_nextshot) {
        gun.nail_nextshot = time + (gun.spiker ? .20 : .15);
        gun.nail_rounds--;
        if (!gun.nail_rounds) gun.nail_ready = FALSE;
        SuperDamageSound();
        W_FireNailShot(off ? -1 : 0, gun.spiker ? 24 : 9);
        if (!gun.spiker) weaponfired(self, off ? 0 : 1);
        self.show_hostile = time+1;
    }
    if (gun.spiker && gun.nail_loaded && !gun.spiker_safe && gun.nail_nextshot > time) {
        // The Blender firing pose leads into bolt travel, feed and return.
        float phase = floor(max(0, .20 - (gun.nail_nextshot-time)) * 25);
        gun.frame = phase == 0 ? 7 : min(6, 2 + phase);
    }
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
