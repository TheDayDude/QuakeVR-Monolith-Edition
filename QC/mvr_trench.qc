// Reserve slot 1 counts Plasma Cell magazines. Slots 0 and 2 import old saves.
const float WID_TRENCH = 103, WID_PLASMA = 104, WID_QUAD = 105;
.float knight_owned, knight_reserve[3], knight_loaded[3], knight_ready[3];
.float knight_stroke, knight_origin, knight_pressed, knight_next, knight_dropped, knight_active;
.float knight_grip_ready, knight_manual_pump;
.float knight_eject_down;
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
        } else if (!k) other.ammo_shells += 8;
        else if (k == 1) other.knight_reserve[1]++;
        else other.ammo_rockets += 4;
        sprint(other, k == 0 ? "Trenchgun + 8 Flak shells\n" :
               k == 1 ? "Plasma Trenchgun + 20-round Plasma Cell\n" : "Quad Launcher + 4 rockets\n");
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
    if (id == WID_TRENCH) {
        pack.weapon = id;
        pack.weaponmodel = MVR_HolsterModel(id,FALSE);
        pack.knight_loaded[0] = KnightCapacity(0);
        pack.knight_ready[0] = 1;
        pack.angles = '0 0 90';
        MVR_PutWeaponDown(pack,self.origin+'0 0 8');
        self.ammo_shells = 4;
        DropEnemyAmmo(1);
        return;
    }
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
        if (self.knight_part.classname == "mvr_live_flak") {
            self.knight_part.movetype = MOVETYPE_BOUNCE;
            self.knight_part.solid = SOLID_TRIGGER;
            setorigin(self.knight_part, self.knight_part.origin);
        } else {
            if (self.knight_part.classname == "mvr_held_plasma_cell")
                self.knight_reserve[1] += self.knight_part.count/20;
            if (self.knight_part.classname == "mvr_held_quad_rocket") self.ammo_rockets++;
            remove(self.knight_part);
        }
        self.knight_part = world;
    }
    self.knight_bolt_pose = self.knight_stroke = self.knight_grip_ready = 0;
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
    // Import reserves from earlier saves.
    if (self.knight_reserve[0] || self.knight_reserve[2]) {
        self.ammo_shells += self.knight_reserve[0];
        self.ammo_rockets += self.knight_reserve[2];
        self.knight_reserve[0] = self.knight_reserve[2] = 0;
    }
    if (self.vrbits0 & MVR_TRACKED) { KnightMagHand(FALSE); KnightMagHand(TRUE); }
    float off_pressed = self.button3 && !self.knight_pressed;
    self.knight_pressed = self.button3;
    float vr = self.vrbits0 & MVR_TRACKED;
    float eject = vr ? self.vrbits0 & (524288 | 1048576) : 0;
    float eject_pressed = eject & ~self.knight_eject_down;
    self.knight_eject_down = eject;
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
    if (main) KnightHand(FALSE, self.weapon, main_pressed, off_pressed, eject_pressed & MVR_SecondaryMask(FALSE));
    if (vr && carried && KnightWeapon(carried.weapon))
        KnightHand(TRUE, carried.weapon, off_pressed, main_pressed, eject_pressed & MVR_SecondaryMask(TRUE));
    if (self.knight_dot && self.weapon != WID_QUAD && self.weapon2 != WID_QUAD) {
        remove(self.knight_dot);
        self.knight_dot = world;
    }
}

float(float grip,float trigger,float pressed,vector palm,vector hand,vector pump,float scale) KnightPump = {
    float state = self.knight_ready[0];
    float separation = vlen(palm-hand);
    float near = vlen(palm-pump)<4;
    if (!self.knight_stroke) {
        if (!grip || (!near && !self.knight_grip_ready)) {
            self.knight_grip_ready = FALSE;
            return FALSE;
        }
        float needed = (state & 2) || (!(state & 1) && self.knight_loaded[0]>0);
        if (!needed && !(trigger && pressed)) {
            self.knight_origin = separation;
            self.knight_grip_ready = TRUE;
            return FALSE;
        }
        if (!self.knight_grip_ready) self.knight_origin = separation;
        self.knight_manual_pump = !needed;
        self.knight_stroke = 1;
    }
    self.knight_grip_ready = FALSE;
    float travel = self.knight_origin-separation;
    vector delta = palm-pump;
    if (!grip || (self.knight_manual_pump && !trigger) || vlen(delta-v_forward*(delta*v_forward))>5) {
        self.knight_stroke = self.knight_bolt_pose = 0;
        return FALSE;
    }
    self.knight_bolt_pose = min(4,max(0,floor(4*travel/(3*scale)+.5)));
    if (self.knight_stroke == 1 && travel>=2.5*scale) {
        self.knight_stroke = 2;
        if (state & 3) {
            MVR_LooseShell(hand+scale*(7*v_forward+5*v_up),65*v_up+40*v_right,state & 1);
            if (state & 1) self.knight_loaded[0]--;
        }
        self.knight_ready[0] &= 4;
    } else if (self.knight_stroke == 2 && travel<.6*scale) {
        self.knight_ready[0] = (state & 4) | (self.knight_loaded[0]>0);
        self.knight_stroke = self.knight_bolt_pose = 0;
        self.knight_grip_ready = TRUE;
        self.knight_origin = separation;
        sound(self,CHAN_ITEM,"flak/pump_reload.wav",.7,ATTN_NORM);
    }
    return TRUE;
}

void(float off, float id, float fire, float pressed, float eject_pressed) KnightHand =
{
    if (!MVR_ReloadReady(off)) return;
    float main = !off;
    float vr = self.vrbits0 & MVR_TRACKED;
    entity carried = self.mvr_offweapon;
    float k = id-WID_TRENCH;
    if (!self.knight_loaded[k] && k != 2) self.knight_ready[k] &= 6;
    float helper = main ? self.button3 : self.button0;
    float helper_free = main ? (!carried && !self.nail_off) : (self.weapon == IT_NO_WEAPON);
    float helper_busy = self.vrbits0 & (main ? 131072 : 262144);
    if (!k) helper_busy |= self.mvr_holster_used & (main ? 1 : 2);
    float grasp = !!(self.vrbits0 & (main ? 2 : 8));
    float grasp_pressed = grasp && !(self.vrbits0 & (main ? 4 : 16));
    float hotspot = main ? self.offhand_hotspot : self.mainhand_hotspot;
    vector support = main ? self.offhandpos : self.handpos;
    vector rot = vr ? MVR_ReloadAngles(off) : self.v_angle;
    makevectors(rot);
    if (MVR_ReloadMirrored(off)) v_right = -v_right;
    vector hand = vr ? MVR_ReloadOrigin(off) : self.origin+self.view_ofs;
    float model_factor = vr ? (k == 2 ? 0.55 : k == 1 ? 0.65 : 0.70) : 1;
    vector feed = hand+model_factor*(v_forward*(k == 2 ? 18 : 5) + v_up*(k == 2 ? 10 : -1));
    vector well = hand+model_factor*((k ? 7.35 : 6)*v_forward + (k ? 1.4 : 2.8)*v_up);
    // The plasma model's side lug sits above the magwell and follows the mirrored weapon.
    vector bolt = hand+model_factor*(5.6*v_forward+3.1*v_right+4.55*v_up)-1.3*v_up;
    vector barrel = hand+model_factor*(v_forward*(k == 2 ? 18 : k == 1 ? 26 : 30)+v_up*(k == 2 ? 10 : 5));
    traceline(hand,barrel,FALSE,self);
    vector muzzle = trace_endpos;
    if (eject_pressed && k != 2 && !(self.knight_ready[k] & 4)) {
        entity mag = KnightUnseatMag(id);
        mag.angles = rot;
        KnightDropMag(mag,well,(main ? self.handvel : self.offhandvel)-30*v_up,
            main ? self.handavel : self.offhandavel);
    } else if (vr && helper_free && !helper_busy) {
        float pumping = FALSE;
        // The pump mutates reload state, and QuakeC can evaluate both sides of &&.
        if (k == 0 && !self.knight_mag[main])
            pumping = KnightPump(grasp,helper,pressed || grasp_pressed,
                support,hand,hand+16*model_factor*v_forward,model_factor);
        if (k != 2) {
            if (!pumping) KnightMagazineReload(main,id,pressed,grasp_pressed,helper,hotspot,support,hand,well,bolt,model_factor);
        } else if (self.knight_part) {
            setorigin(self.knight_part,support);
            self.knight_part.angles = main ? self.offhandrot : self.handrot;
            float holding = self.knight_part.button0 ? helper : grasp;
            float distance = vlen(support-feed);
            float can_load = self.knight_loaded[2] < 4;
            if (holding && can_load && distance < 6.5) MVR_LoadHover(main);
            if (!holding) {
                if (hotspot == 12) MVR_AmmoPouchSound();
                KnightClearReload();
            } else if (can_load && distance < 5) {
                self.knight_loaded[2]++;
                sound(self,CHAN_ITEM,"mmml/silo_load.wav",.65,ATTN_NORM);
                remove(self.knight_part);
                self.knight_part = world;
            }
        } else if ((grasp_pressed || pressed) && hotspot == 12 && self.ammo_rockets > 0) {
            self.knight_part = spawn();
            self.knight_part.classname = "mvr_held_quad_rocket";
            self.knight_part.button0 = !grasp_pressed;
            self.ammo_rockets--;
            setmodel(self.knight_part,"progs/mvr_quadround.mdl");
            setorigin(self.knight_part,support);
        }
    } else if (vr) KnightClearReload();
    if (!vr && !self.knight_loaded[k]) {
        float reserve = !k ? self.ammo_shells : k == 1 ? floor(self.knight_reserve[1]*20+.5) : self.ammo_rockets;
        float rounds = min(KnightCapacity(k),reserve);
        if (!k) self.ammo_shells -= rounds;
        else if (k == 1) self.knight_reserve[1] -= rounds/20;
        else self.ammo_rockets -= rounds;
        self.knight_loaded[k] = rounds;
    }
    float pose = k == 2 ? 0 : ((self.knight_ready[k] & 4) ? 5 : 0) + self.knight_bolt_pose;
    if (main) self.weaponframe = pose;
    else self.weaponframe2 = carried.frame = pose;
    if (MVR_Carrying(off)) {
        if (main) self.currentammo = self.knight_loaded[k];
        return;
    }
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
    if (!fire || self.knight_stroke) return;
    if (!self.knight_loaded[k] || (vr && k != 2 && !(self.knight_ready[k] & 1))) {
        MVR_DryFire(vr);
        return;
    }
    if (time < next) return;
    self.knight_loaded[k]--;
    if (!k) self.knight_ready[0] = (self.knight_ready[0] & 4) | 2;
    else if (k == 1) self.knight_ready[k] = (self.knight_ready[k] & 4) | (self.knight_loaded[k] > 0);
    if (main) {
        self.currentammo = self.knight_loaded[k];
        self.knight_next = time+(k == 1 ? .16 : .45);
    } else carried.attack_finished = time+(k == 1 ? .16 : .45);
    self.show_hostile = time+1;
    self.effects |= EF_MUZZLEFLASH;
    if (vr) weaponfired(self,main);
    if (k == 0) {
        sound(self,CHAN_WEAPON,"weapons/sgun1.wav",1,ATTN_NORM);
        ClearMultiDamage();
        FireBulletsFrom(8,dir,'0.035 0.035 0',TRUE,muzzle);
        ApplyMultiDamage();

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
