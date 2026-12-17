.entity knight_mag[2];
.float knight_bolt_pose;
// Ready bit 0 represents a chambered round; bit 2 marks an empty magwell.
// knight_loaded includes the chamber, as in existing saves and holstered guns.
float(entity mag, float off) KnightCanHoldMag = {
    float gun = off ? self.weapon2 : self.weapon;
    return mag.classname == "mvr_knight_mag" && !self.knight_mag[off] &&
        (!gun || gun == IT_NO_WEAPON) && !self.mvr_pistol_round[off] &&
        !self.nail_mag && !(self.mvr_mag && off != self.mvr_mag_off);
}

void(entity mag, float off, float pinch) KnightHoldMag = {
    self.knight_mag[off] = mag;
    mag.owner = self;
    mag.mvr_held_ammo_forward = '0 0 0';
    MVR_SwingHeldAmmo(mag,off ? self.offhandrot : self.handrot);
    mag.button0 = pinch;
    mag.movetype = MOVETYPE_NONE;
    mag.solid = SOLID_NOT;
    mag.vr_rigid = FALSE;
    mag.flags &~= FL_ONGROUND;
    mag.velocity = mag.avelocity = mag.vr_spin = '0 0 0';
    setorigin(mag,off ? self.offhandpos : self.handpos);
    sound(mag,CHAN_AUTO,"vr/phys/grab_metal1.wav",.7,ATTN_NORM);
}

entity(float id, float rounds) KnightNewMag = {
    entity mag = spawn();
    mag.classname = "mvr_knight_mag";
    mag.weapon = id;
    mag.count = rounds;
    setmodel(mag,id == WID_TRENCH ? "progs/trenchgun_mag.mdl" : "progs/plasmatrench_mag.mdl");
    setsize(mag,'-1.5 -1 -1','1.5 1 1');
    return mag;
}

entity(float id) KnightUnseatMag = {
    float k = id-WID_TRENCH;
    float chamber = self.knight_ready[k] & 1;
    entity mag = KnightNewMag(id,self.knight_loaded[k]-chamber);
    self.knight_loaded[k] = chamber;
    self.knight_ready[k] |= 4;
    return mag;
}

void(entity mag, vector pos, vector release_velocity, vector spin) KnightDropMag = {
    mag.owner = world;
    mag.wait = 0;
    mag.movetype = MOVETYPE_TOSS;
    mag.solid = SOLID_TRIGGER;
    mag.vr_rigid = TRUE;
    mag.velocity = release_velocity;
    mag.avelocity = '0 0 0';
    mag.vr_spin = spin;
    setorigin(mag,pos);
}

void(float off) KnightMagHand = {
    entity mag = self.knight_mag[off];
    vector palm = off ? self.offhandpos : self.handpos;
    float grip = off ? 2 : 8;
    if (!mag) {
        if (!(self.vrbits0 & grip) || (self.vrbits0 & (grip*2)) || self.health <= 0) return;
        mag = MVR_ClosestLooseRound(palm,"mvr_knight_mag");
        if (mag && !mag.fg_state && KnightCanHoldMag(mag,off))
            KnightHoldMag(mag,off,FALSE);
        return;
    }
    setorigin(mag,palm);
    MVR_SwingHeldAmmo(mag,off ? self.offhandrot : self.handrot);
    float holding = (self.vrbits0 & grip) || (mag.button0 && (off ? self.button3 : self.button0));
    if (holding && self.health > 0) return;
    self.knight_mag[off] = world;
    if (self.health > 0 && (off ? self.offhand_hotspot : self.mainhand_hotspot) == 12) {
        if (mag.weapon == WID_TRENCH) self.ammo_shells += mag.count;
        else self.knight_reserve[1] += mag.count/20;
        MVR_AmmoPouchSound();
        remove(mag);
    } else {
        KnightDropMag(mag,palm,off ? self.offhandvel : self.handvel,
            off ? self.offhandavel : self.handavel);
    }
}

void(float off,float id,float pressed,float grip_pressed,float helper,float hotspot,
        vector palm,vector hand,vector well,vector bolt,float scale) KnightMagazineReload = {
    float k = id-WID_TRENCH;
    entity mag = self.knight_mag[off];
    float chamber = self.knight_ready[k] & 1;
    float empty = self.knight_ready[k] & 4;
    vector delta = palm-well;
    float depth = delta*v_up;
    float lateral = vlen(delta-depth*v_up);
    float bolt_distance = vlen(palm-bolt);
    float at_magazine = !empty && lateral < 3 && depth < 1 && depth > -4;
    float along = (palm-hand)*v_forward;
    if (mag) {
        if (mag.weapon != id || !empty) return;
        if (depth < -1.5*scale && lateral < 4) mag.wait = 0;
        if (mag.wait && lateral < 2 && depth < 1.5 && depth >= -1.5*scale) {
            setorigin(mag,well+min(0,depth)*v_up);
            mag.angles = MVR_ReloadAngles(!off);
        }
        if (mag.wait || lateral >= 3 || depth < -5 || depth > 1.5) return;
        MVR_LoadHover(off);
        setorigin(mag,well+min(0,depth)*v_up);
        mag.angles = MVR_ReloadAngles(!off);
        if (depth < -.6*scale) return;
        self.knight_loaded[k] = chamber + mag.count;
        self.knight_ready[k] &= 3;
        self.knight_mag[off] = world;
        sound(mag,CHAN_AUTO,"vr/reload_mag_in.wav",.8,ATTN_NORM);
        remove(mag);
    } else if (k && self.knight_stroke) {
        float travel = self.knight_origin-along;
        vector rail = palm-bolt;
        if (!helper || vlen(rail-(rail*v_forward)*v_forward) > 6 ||
                (self.knight_stroke == 2 && travel < .5*scale)) {
            if (self.knight_stroke == 2) {
                if (!empty && self.knight_loaded[k] > 0) self.knight_ready[k] |= 1;
                sound(self,CHAN_ITEM,"vr/bolt_release.wav",.8,ATTN_NORM);
            }
            self.knight_stroke = self.knight_bolt_pose = 0;
        } else {
            self.knight_bolt_pose = min(4,max(0,floor(travel/(3.2*scale)*4+.5)));
            if (self.knight_stroke == 1 && travel >= 2.6*scale) {
                self.knight_stroke = 2;
                sound(self,CHAN_ITEM,"vr/bolt_pull.wav",.7,ATTN_NORM);
            }
        }
    } else if (k && helper && (pressed || (!chamber && !empty && self.knight_loaded[k] > 0)) &&
            hotspot != 12 && bolt_distance < 4.5 && (!at_magazine || bolt_distance <= vlen(delta))) {
        self.knight_origin = along;
        self.knight_stroke = 1;
    } else if (pressed && at_magazine) {
        mag = KnightUnseatMag(id);
        KnightHoldMag(mag,off,TRUE);
        mag.wait = 1;
        setorigin(mag,well);
    } else if ((grip_pressed || pressed) && hotspot == 12) {
        float rounds = min(KnightCapacity(k),k ? floor(self.knight_reserve[1]*20+.5) : self.ammo_shells);
        if (rounds <= 0) return;
        if (k) self.knight_reserve[1] -= rounds/20;
        else self.ammo_shells -= rounds;
        KnightHoldMag(KnightNewMag(id,rounds),off,!grip_pressed);
        self.knight_mag[off].wait = 1;
    }
}
