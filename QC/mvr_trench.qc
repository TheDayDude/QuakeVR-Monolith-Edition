// Each drop grants one full reload. Reserves count shells, magazines, or rockets.
const float WID_TRENCH = 103, WID_PLASMA = 104, WID_QUAD = 105;
.float knight_owned, knight_reserve[3], knight_loaded[3], knight_ready[3];
.float knight_stroke, knight_origin, knight_pressed, knight_next, knight_dropped, knight_active;
.float knight_grip_ready, knight_manual_pump;
.entity knight_part, knight_dot;
.vector knight_target;
float parm43, parm44, parm45, parm46, parm47, parm48, parm49;

float(float id) KnightWeapon = { return id >= WID_TRENCH && id <= WID_QUAD; }
float(float k) KnightBit = { return k == 0 ? 1 : k == 1 ? 2 : 4; }
float(float k) KnightCapacity = { return k == 0 ? 8 : k == 1 ? 20 : 4; }

void() KnightPackTouch =
{
    if (other.classname != "player" || other.health <= 0) return;
    float k = self.weapon-WID_TRENCH;
    float first = !(other.knight_owned & KnightBit(k));
    entity pack = self;
    if (first && MVR_WalkoverWithWeapon(other)) {
        entity gun = spawn();
        gun.weapon = pack.weapon;
        gun.weaponmodel = MVR_HolsterModel(gun.weapon, FALSE);
        gun.knight_loaded[k] = KnightCapacity(k);
        gun.knight_ready[k] = 1;
        gun.angles = '0 0 90';
        MVR_PutWeaponDown(gun, pack.origin + '0 0 8');
    } else {
        other.knight_owned |= KnightBit(k);
        if (first) {
            other.knight_loaded[k] = KnightCapacity(k);
            other.knight_ready[k] = 1;
            self = other;
            if ((self.vrbits0 & MVR_TRACKED) && self.mvr_grabbing_weapon &&
                self.mvr_grabbing_offhand && !self.weapon2)
                MVR_EquipOffPickup(pack.weapon);
            else W_ChangeWeapon(pack.weapon,TRUE);
            self = pack;
        } else other.knight_reserve[k] += k == 1 ? 1 : KnightCapacity(k);
        sprint(other, k == 0 ? "Trenchgun + 8 trench shells\n" :
               k == 1 ? "Plasma Trenchgun + 20-round magazine\n" : "Quad Launcher + 4 guided rockets\n");
        sound(other,CHAN_ITEM,"weapons/lock4.wav",1,ATTN_NORM);
    }
    if (pack.classname == "knight_backpack") remove(pack);
    else {
        pack.solid = SOLID_NOT;
        ItemTouched();
    }
}

void(float id, string pickupmodel) KnightMapWeapon =
{
    self.weapon = id;
    self.touch = KnightPackTouch;
    setmodel(self,pickupmodel);
    setsize(self,'-16 -16 -4','16 16 12');
    StartItem();
}

void() weapon_trenchgun = { KnightMapWeapon(WID_TRENCH,"progs/v_trenchgun.mdl"); }
void() weapon_plasma_trenchgun = { KnightMapWeapon(WID_PLASMA,"progs/v_plasmatrench.mdl"); }
void() weapon_quad_launcher = { KnightMapWeapon(WID_QUAD,"progs/v_quadlauncher.mdl"); }

void(float id) KnightDrop =
{
    if (self.knight_dropped) return;
    self.knight_dropped = TRUE;
    entity pack = spawn();
    pack.classname = "knight_backpack";
    pack.weapon = id;
    pack.movetype = MOVETYPE_TOSS;
    pack.solid = SOLID_TRIGGER;
    pack.flags = FL_ITEM;
    setmodel(pack,"progs/backpack.mdl");
    setsize(pack,'-10 -10 0','10 10 16');
    setorigin(pack,self.origin);
    pack.velocity_z = 140;
    pack.touch = KnightPackTouch;
    pack.think = SUB_Remove;
    pack.nextthink = time+120;
}

void() KnightClearReload =
{
    if (self.knight_part) {
        if (self.knight_part.classname == "mvr_live_trench") {
            self.knight_part.movetype = MOVETYPE_BOUNCE;
            self.knight_part.solid = SOLID_TRIGGER;
            setorigin(self.knight_part, self.knight_part.origin);
        } else remove(self.knight_part);
        self.knight_part = world;
    }
    self.knight_stroke = self.knight_grip_ready = 0;
}

void() KnightClearHands =
{
    KnightClearReload();
    if (self.knight_dot) { remove(self.knight_dot); self.knight_dot = world; }
    self.knight_active = 0;
}

void() KnightGuide =
{
    entity player = self.trueowner;
    if (time >= self.lifetime_finished) { SoldierMissileExplode(); return; }
    if (player.health > 0 && (player.weapon == WID_QUAD || player.weapon2 == WID_QUAD))
        self.velocity = min(900,vlen(self.velocity)*2)*ShalTurnToward(player.knight_target,180);
    self.angles = vectoangles(self.velocity);
    self.nextthink = time+.05;
}

void() KnightFrame =
{
    float off_pressed = self.button3 && !self.knight_pressed;
    self.knight_pressed = self.button3;
    float vr = self.vrbits0 & MVR_TRACKED;
    float main = KnightWeapon(self.weapon);
    entity carried = self.mvr_offweapon;
    // The sign identifies the active hand so transfers reset the reload gesture.
    float active = 0;
    if (main) active = self.weapon;
    else if (vr && carried && KnightWeapon(carried.weapon)) active = -carried.weapon;
    if (self.knight_active != active) {
        KnightClearHands();
        self.knight_active = active;
    }
    if (!active || self.health <= 0) return;

    float main_pressed = self.button0 && !self.attackpressed;
    if (main) KnightHand(FALSE, self.weapon, main_pressed, off_pressed);
    if (vr && carried && KnightWeapon(carried.weapon))
        KnightHand(TRUE, carried.weapon, off_pressed, main_pressed);
    if (self.knight_dot && self.weapon != WID_QUAD && self.weapon2 != WID_QUAD) {
        remove(self.knight_dot);
        self.knight_dot = world;
    }
}

float(float trigger, float pressed, float grasp, float grasp_pressed,
      vector hand, vector support, vector action, float scale) KnightTrenchPump =
{
    float at_pump = grasp && vlen(support-action) < 4;
    float needs_pump = self.knight_ready[0] == 2 ||
        (!self.knight_ready[0] && self.knight_loaded[0]);
    float axial_position = (support-hand)*v_forward;
    if (!self.knight_stroke) {
        if (needs_pump && grasp && (at_pump || self.knight_grip_ready)) {
            if (!self.knight_grip_ready) self.knight_origin = axial_position;
            self.knight_stroke = 1;
            self.knight_manual_pump = FALSE;
        } else if (at_pump && trigger && (pressed || grasp_pressed)) {
            self.knight_origin = axial_position;
            self.knight_stroke = 1;
            self.knight_manual_pump = TRUE;
        } else {
            self.knight_grip_ready = at_pump;
            if (at_pump) self.knight_origin = axial_position;
            return FALSE;
        }
    }
    self.knight_grip_ready = FALSE;
    float travel = self.knight_origin - axial_position;
    if (!grasp || (self.knight_manual_pump && !trigger) ||
            vlen(support-action+travel*v_forward) > 6) {
        self.knight_stroke = 0;
    } else if (self.knight_stroke == 1 && travel >= 2.5*scale) {
        self.knight_stroke = 2;
        if (self.knight_ready[0]) {
            float live = self.knight_ready[0] == 1;
            entity shell = MVR_LooseShell(hand+scale*(7*v_forward+5*v_up),65*v_up+40*v_right,live);
            if (live) {
                shell.classname = "mvr_live_trench";
                self.knight_loaded[0]--;
            }
        }
        self.knight_ready[0] = 0;
    } else if (self.knight_stroke == 2 && travel < .6*scale) {
        self.knight_ready[0] = self.knight_loaded[0] > 0;
        self.knight_stroke = 0;
        self.knight_grip_ready = at_pump;
        if (at_pump) self.knight_origin = axial_position;
        sound(self,CHAN_ITEM,"flak/pump_reload.wav",.7,ATTN_NORM);
    }
    return TRUE;
}

void(float off, float id, float fire, float pressed) KnightHand =
{
    float main = !off;
    float vr = self.vrbits0 & MVR_TRACKED;
    entity carried = self.mvr_offweapon;
    float k = id-WID_TRENCH;
    float helper = main ? self.button3 : self.button0;
    float helper_free = main ? (!carried && !self.nail_off) : (self.weapon == IT_NO_WEAPON);
    float helper_busy = self.vrbits0 & (main ? 131072 : 262144);
    if (!k) helper_busy |= self.mvr_holster_used & (main ? 1 : 2);
    float grasp = !!(self.vrbits0 & (main ? 2 : 8));
    float grasp_pressed = grasp && !(self.vrbits0 & (main ? 4 : 16));
    float hotspot = main ? self.offhand_hotspot : self.mainhand_hotspot;
    vector support = main ? self.offhandpos : self.handpos;
    makevectors(vr ? (main ? self.handrot : self.offhandrot) : self.v_angle);
    if (!k && !main) v_right = -v_right;
    vector hand = vr ? (main ? self.handpos : self.offhandpos) : self.origin+self.view_ofs;
    float model_factor = vr ? (k == 2 ? 0.55 : k == 1 ? 0.65 : 0.70) : 1;
    vector feed = hand+model_factor*(v_forward*(k == 2 ? 18 : 5) + v_up*(k == 2 ? 10 : -1));
    vector action = hand+model_factor*(v_forward*(k == 0 ? 16 : 5)+v_up*(k == 0 ? 0 : 5));
    vector barrel = hand+model_factor*(v_forward*(k == 2 ? 18 : k == 1 ? 26 : 30)+v_up*(k == 2 ? 10 : 5));
    traceline(hand,barrel,FALSE,self);
    vector muzzle = trace_endpos;
    if (vr && helper_free && !helper_busy) {
        float pumping = FALSE;
        if (!k && !self.knight_part) {
            pumping = KnightTrenchPump(helper, pressed, grasp, grasp_pressed, hand, support, action, model_factor);
            if (!pumping && grasp_pressed) {
                self.knight_part = MVR_ClosestLooseRound(support,"mvr_live_trench");
                if (self.knight_part) {
                    self.knight_part.movetype = MOVETYPE_NONE;
                    self.knight_part.solid = SOLID_NOT;
                    self.knight_part.velocity = self.knight_part.avelocity = '0 0 0';
                }
            }
        }
        if (self.knight_part) {
            self.knight_grip_ready = FALSE;
            setorigin(self.knight_part,support);
            self.knight_part.angles = main ? self.offhandrot : self.handrot;
            if (self.knight_part.count && vlen(support-feed) > 4) self.knight_part.wait = 0;
            if (self.knight_part.classname == "mvr_live_trench") {
                if (!grasp && hotspot == 12) {
                    self.knight_reserve[0]++;
                    remove(self.knight_part);
                    self.knight_part = world;
                } else if (!grasp) KnightClearReload();
                else if (vlen(support-feed) < 3 && self.knight_loaded[0] < KnightCapacity(0)) {
                    self.knight_loaded[0]++;
                    sound(self,CHAN_ITEM,"mmml/silo_load.wav",.65,ATTN_NORM);
                    remove(self.knight_part);
                    self.knight_part = world;
                }
            } else if (k == 1 && self.knight_part.count && !helper && hotspot == 12) {
                self.knight_reserve[k] = (floor(self.knight_reserve[k]*20+.5)+self.knight_part.count)/20;
                remove(self.knight_part);
                self.knight_part = world;
            } else if (!self.knight_part.wait && vlen(support-feed) < (k == 2 ? 5 : 3) &&
                    self.knight_loaded[k] < KnightCapacity(k)) {
                if (k == 1) {
                    // Reserve is saved in magazine units. Keep the old magazine's rounds.
                    float rounds = floor(self.knight_reserve[k]*20+.5);
                    float supplied = self.knight_part.count ? self.knight_part.count : min(20,rounds);
                    self.knight_reserve[k] = (rounds-(self.knight_part.count ? 0 : supplied)+self.knight_loaded[k])/20;
                    self.knight_loaded[k] = supplied;
                    self.knight_ready[k] = 0;
                } else self.knight_reserve[k]--;
                if (k != 1) self.knight_loaded[k]++;
                sound(self,CHAN_ITEM,"mmml/silo_load.wav",.65,ATTN_NORM);
                remove(self.knight_part); self.knight_part = world;
            } else if (!helper) KnightClearReload();
        } else if (k == 1 && pressed && self.knight_loaded[k] && vlen(support-feed) < 3) {
            self.knight_part = spawn();
            self.knight_part.count = self.knight_loaded[k];
            self.knight_part.wait = 1;
            self.knight_loaded[k] = self.knight_ready[k] = 0;
            setmodel(self.knight_part,"progs/mvr_nailmag.mdl");
            setorigin(self.knight_part,support);
        } else if (!pumping && pressed && hotspot == 12 && self.knight_reserve[k] > 0) {
            self.knight_part = spawn();
            setmodel(self.knight_part,k == 2 ? "progs/proj_missile.mdl" : k == 1 ? "progs/mvr_nailmag.mdl" : "progs/mvr_flakshell.mdl");
            setorigin(self.knight_part,support);
        } else if (pressed && k == 1 && vlen(support-action) < 4) {
            self.knight_origin = (support-hand)*v_forward;
            self.knight_stroke = 1;
        } else if (k == 1 && self.knight_stroke) {
            float travel = self.knight_origin-(support-hand)*v_forward;
            if (!helper || vlen(support-action+travel*v_forward)>6) self.knight_stroke = 0;
            else if (self.knight_stroke == 1 && travel >= 2.5*model_factor) {
                self.knight_stroke = 2;
                self.knight_ready[k] = 0;
            } else if (self.knight_stroke == 2 && travel < .6*model_factor) {
                self.knight_ready[k] = self.knight_loaded[k] > 0;
                self.knight_stroke = 0;
                sound(self,CHAN_ITEM,"flak/pump_reload.wav",.7,ATTN_NORM);
            }
        }
    } else if (vr) KnightClearReload();
    if (!vr && !self.knight_loaded[k] && self.knight_reserve[k] > 0) {
        float units = k == 1 ? min(1,self.knight_reserve[k]) : min(KnightCapacity(k),self.knight_reserve[k]);
        self.knight_reserve[k] -= units;
        self.knight_loaded[k] = k == 1 ? floor(units*20+.5) : units;
    }
    float pose = !k && self.knight_stroke == 2;
    if (main) self.weaponframe = pose;
    else self.weaponframe2 = carried.frame = pose;
    makevectors(vr ? (main ? self.shotrot : self.offshotrot) : self.v_angle);
    vector dir = v_forward;
    if (k == 2) {
        traceline(muzzle,muzzle+dir*8192,FALSE,self);
        self.knight_target = vr ? trace_endpos : trace_endpos-'0 0 10';
        if (!self.knight_dot) {
            self.knight_dot = spawn();
            setmodel(self.knight_dot,"progs/fx/spark_laser1.mdl");
        }
        setorigin(self.knight_dot,trace_endpos-dir);
    }
    if (main) self.currentammo = self.knight_loaded[k];
    float next = main ? self.knight_next : carried.attack_finished;
    if (!fire || time < next || !self.knight_loaded[k] ||
        (vr && k != 2 && self.knight_ready[k] != 1) || self.knight_stroke) return;
    self.knight_loaded[k]--;
    if (main) {
        self.currentammo = self.knight_loaded[k];
        self.knight_next = time+(k == 1 ? .16 : .45);
    } else carried.attack_finished = time+(k == 1 ? .16 : .45);
    self.show_hostile = time+1;
    self.effects |= EF_MUZZLEFLASH;
    if (k == 0) {
        sound(self,CHAN_WEAPON,"weapons/sgun1.wav",1,ATTN_NORM);
        ClearMultiDamage();
        FireBulletsFrom(8,dir,'0.035 0.035 0',TRUE,muzzle);
        ApplyMultiDamage();
        self.knight_ready[k] = 2;
    } else if (k == 1) {
        sound(self,CHAN_WEAPON,"enforcer/enfire.wav",1,ATTN_NORM);
        launch_laser(muzzle,dir*600);
    } else {
        MMML_FireSound();
        entity rocket = launch_projectile(muzzle,dir*72,"voreball");
        SUB_ChangeModel(rocket,"progs/proj_missile.mdl");
        rocket.touch = SoldierMissileTouch;
        rocket.think = KnightGuide;
        rocket.nextthink = time+.05;
        rocket.lifetime_finished = time+5;
    }
}
