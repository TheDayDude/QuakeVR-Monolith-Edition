//=============================================================================================
// multi-hit melee sweeping code by bmFbr, edits by Kebby
//=============================================================================================
/*
	Wrench 
	{0-70}
	v_wrench
	
	0  idle
	1-10  draw > idle
	11-(14)-[26]-30  swing
	31-(34)-[46]-50  swing
	51-(54)-[66]-70  swing
	~~~
	71-80  twirl
	81-101  idle loop
	
	*swing (hit) [skip] > idle
	
	MD3
	v_wrench_gloves
	v_wrench
*/
//=============================================================================================

float(float id) MVR_MeleeKind =
{
    if (id == WID_MACE) return MVR_MACE;
    if (id == WID_GREATSWORD) return MVR_GREATSWORD;
    return 0;
}

string(float kind) MVR_MeleeModel =
{
    if (kind == MVR_MACE) return "progs/v_mvrmace.mdl";
    if (kind == MVR_GREATSWORD) return "progs/v_mvrsword.mdl";
    return "progs/v_mvrwrench.mdl";
}

void() MVR_MeleePickup =
{
    if (other.classname != "player" || other.health <= 0 || (other.vrbits0 & MVR_TRACKED)) return;
    if (other.melee_owned & self.melee_kind) return;
    other.melee_owned |= self.melee_kind;
    sprint(other, self.melee_kind == MVR_MACE ? "Picked up Trench Mace.\n" : "Picked up Greatsword.\n");
    sound(other, CHAN_ITEM, "weapons/pkup.wav", 1, ATTN_NORM);
    entity drop = self;
    remove(drop);
}

void(entity drop, float kind, vector pos) MVR_InitMeleePickup =
{
    drop.classname = "mvr_melee_pickup";
    drop.melee_kind = kind;
    drop.netname = kind == MVR_MACE ? "Trench Mace" : "Greatsword";
    drop.movetype = MOVETYPE_TOSS;
    drop.solid = SOLID_TRIGGER;
    drop.touch = MVR_MeleePickup;
    drop.angles_z = 90;
    setmodel(drop, kind == MVR_MACE ? "progs/v_trenchmace.mdl" : "progs/v_greatsword.mdl");
    setsize(drop, '-14 -14 -3', '14 14 8');
    setorigin(drop, pos);
}

void() weapon_trenchmace = { MVR_InitMeleePickup(self, MVR_MACE, self.origin); }
void() weapon_greatsword = { MVR_InitMeleePickup(self, MVR_GREATSWORD, self.origin); }

void(float kind) MVR_DropMelee =
{
    if (self.melee_dropped) return;
    self.melee_dropped = TRUE;
    entity drop = spawn();
    MVR_InitMeleePickup(drop, kind, self.origin + '0 0 12');
    drop.velocity = '0 0 110';
}

float() weaponanim_wrench =
{
	if (!(self.vrbits0 & MVR_TRACKED) && self.weapon == IT_AXE && has_berserk(self))
		return weaponanim_berserk();

	if (self.vrbits0 & MVR_TRACKED) return FALSE;

	if (MVR_MeleeKind(self.weapon) && self.attack_finished <= time) {
        self.attack_finished = time + 0.8;
        sound(self, CHAN_OTHER, "impact/wrench_swing.wav", 1, ATTN_NORM);
        SUB_CallAsSelf(player_wrench1, self.animcontroller);
        W_FireWrench();
        return FALSE;
    }
    if (self.attack_finished > time)
		return FALSE;

	//sound (self, CHAN_OTHER, "weapons/ax1.wav", 1, ATTN_NORM);
	sound (self, CHAN_OTHER, "impact/wrench_swing.wav", 1, ATTN_NORM);
	SuperDamageSound();
	
	self.attack_finished = time + 0.8;
	
	
	local float r = floor(random()*3);
	if 	(r== 0)	self.weaponframe = 11;
	else if (r== 1)	self.weaponframe = 31;
	else		self.weaponframe = 51;
	
	// converts weaponframe to a 0-4 integer selector for the player animation
	//player_axe_start(self.animcontroller, (self.weaponframe - 1)/20);
	
	
	SUB_CallAsSelf(player_wrench1, self.animcontroller);
	
	
	self.think = weaponanim_wrench_loop;
	self.nextthink = time + 0.05;

	return FALSE; // axe swing will never count as fired until it hits something
}

void() weaponanim_wrench_loop =
{
	if (self.weaponframe == 14 || self.weaponframe == 34 || self.weaponframe == 54)
		W_FireWrench();

	if (self.weaponframe == 30 || self.weaponframe == 50 || self.weaponframe == 70)
	{
		self.weaponframe = 10;
		return;
	}
	else 	self.weaponframe++;

	self.think = weaponanim_wrench_loop;
	self.nextthink = time + 0.05;
}

////////////////////////////////////////////////////////////////////////////////////////////////

void() weaponanim_draw_wrench =
{		
	if (!(self.vrbits0 & MVR_TRACKED) && self.weapon == IT_AXE && has_berserk(self)) {
		weaponanim_draw_berserker();
		return;
	}

	if (MVR_MeleeKind(self.weapon) || (self.vrbits0 & MVR_TRACKED)) {
        self.weaponmodel = (self.vrbits0 & MVR_TRACKED) ? MVR_MeleeModel(MVR_MeleeKind(self.weapon)) : (self.weapon == WID_MACE ? "progs/v_trenchmace.mdl" : "progs/v_greatsword.mdl");
        self.weaponframe = 0;
        return;
    }

    sound (self, CHAN_AUTO, "misc/draw1.wav", 0.1, ATTN_NORM);
	
	self.weaponframe = 1;
	
	self.think = weaponanim_draw_loop;
	self.nextthink = time + 0.033;
}

/*
void() wrench_hitsound =
{
	if (random() < 0.5)	sound (self, CHAN_WEAPON, "weapons/axhit1.wav", 1, ATTN_NORM);
	else			sound (self, CHAN_WEAPON, "weapons/axhit2.wav", 1, ATTN_NORM);
}
*/
//=============================================================================================

void(float wrenchhit_volume) sound_wrench_hit_enemy =
{
	local float r = floor(random()*4);
	if 	(r == 0)	sound (self, CHAN_AUTO, "impact/wrench_impact1.wav", wrenchhit_volume, ATTN_NORM);
	else if (r == 1)	sound (self, CHAN_AUTO, "impact/wrench_impact2.wav", wrenchhit_volume, ATTN_NORM);
	else if (r == 2)	sound (self, CHAN_AUTO, "impact/wrench_impact3.wav", wrenchhit_volume, ATTN_NORM);
	else 			sound (self, CHAN_AUTO, "impact/wrench_impact4.wav", wrenchhit_volume, ATTN_NORM);
}
//=============================================================================================

void(float meleehit_volume) sound_melee_hit_player =
{
	local float r = floor(random()*4);
	if 	(r == 0)	sound (self, CHAN_AUTO, "impact/hit_player1.wav", meleehit_volume, ATTN_NORM);
	else if (r == 1)	sound (self, CHAN_AUTO, "impact/hit_player2.wav", meleehit_volume, ATTN_NORM);
	else if (r == 2)	sound (self, CHAN_AUTO, "impact/hit_player3.wav", meleehit_volume, ATTN_NORM);
	else 			sound (self, CHAN_AUTO, "impact/hit_player4.wav", meleehit_volume, ATTN_NORM);
}
//=============================================================================================

void(float wrenchclank_volume) sound_wrench_hit_world =
{
	sound (self, CHAN_AUTO, "impact/wrench_clink.wav", wrenchclank_volume, ATTN_NORM);
	//if (random() < 0.5)	sound (self, CHAN_AUTO, "impact/wrench_clank1.wav", wrenchclank_volume, ATTN_NORM);
	//else			sound (self, CHAN_AUTO, "impact/wrench_clank2.wav", wrenchclank_volume, ATTN_NORM);
}

//=============================================================================================

.float	wrenchhitme;

void() W_FireWrench =
{
	local	vector	source;
	
	entity hitent1, hitent2;
	vector hitpos1, hitpos2;
	float shortest_hit1 = 1000;
	float shortest_hit2 = 1000;

	makevectors (self.v_angle);
	source = self.origin + self.view_ofs - v_up*0;

	traceline2 (source, source + v_forward*60 - v_right*40, self, FALSE);
	if (trace_fraction < 1) {
		shortest_hit1 = vlen(trace_endpos - source);
		hitent1 = trace_ent;
		hitpos1 = trace_endpos;
 	}

	traceline2 (source, source + v_forward*72 - v_right*20, self, FALSE);
	if (trace_fraction < 1) {
		if (trace_ent == hitent1 && vlen(trace_endpos - source) < shortest_hit1) {
			shortest_hit1 = vlen(trace_endpos - source);
			hitent1 = trace_ent;
			hitpos1 = trace_endpos;
		}
		if (trace_ent != hitent1 && vlen(trace_endpos - source) < shortest_hit2) {
			shortest_hit2 = vlen(trace_endpos - source);
			hitent2 = trace_ent;
			hitpos2 = trace_endpos;
		}
	}

	traceline2 (source, source + v_forward*86, self, FALSE);
	if (trace_fraction < 1) {
		if (trace_ent == hitent1 && vlen(trace_endpos - source) < shortest_hit1) {
			shortest_hit1 = vlen(trace_endpos - source);
			hitent1 = trace_ent;
			hitpos1 = trace_endpos;
		}
		if (trace_ent != hitent1 && vlen(trace_endpos - source) < shortest_hit2) {
			shortest_hit2 = vlen(trace_endpos - source);
			hitent2 = trace_ent;
			hitpos2 = trace_endpos;
		}
	}

	traceline2 (source, source + v_forward*72 + v_right*20, self, FALSE);
	if (trace_fraction < 1) {
		if (trace_ent == hitent1 && vlen(trace_endpos - source) < shortest_hit1) {
			shortest_hit1 = vlen(trace_endpos - source);
			hitent1 = trace_ent;
			hitpos1 = trace_endpos;
		}
		if (trace_ent != hitent1 && vlen(trace_endpos - source) < shortest_hit2) {
			shortest_hit2 = vlen(trace_endpos - source);
			hitent2 = trace_ent;
			hitpos2 = trace_endpos;
		}
	}

	traceline2 (source, source + v_forward*60 + v_right*40, self, FALSE);
	if (trace_fraction < 1) {
		if (trace_ent == hitent1 && vlen(trace_endpos - source) < shortest_hit1) {
			shortest_hit1 = vlen(trace_endpos - source);
			hitent1 = trace_ent;
			hitpos1 = trace_endpos;
		}
		if (trace_ent != hitent1 && vlen(trace_endpos - source) < shortest_hit2) {
			shortest_hit2 = vlen(trace_endpos - source);
			hitent2 = trace_ent;
			hitpos2 = trace_endpos;
		}
	}

	if (shortest_hit1 == 1000 && shortest_hit2 == 1000) {
		return;
	}

	self.show_hostile = time + 1; // hit something, so alert monsters
	
	vector dir = v_right * 20 - v_up*5; // direction for blood particles

	if (shortest_hit1 < 1000) hitwrench(hitent1, hitpos1 - v_forward*4, dir, MVR_MeleeKind(self.weapon));
	if ((MVR_MeleeKind(self.weapon) != MVR_MACE || shortest_hit1 == 1000 || !hitent1.takedamage) && shortest_hit2 < 1000 && hitent1 != hitent2) hitwrench(hitent2, hitpos2 - v_forward*4, dir, MVR_MeleeKind(self.weapon));
};
//=============================================================================================

void(entity hitent, vector org, vector dir, float kind) hitwrench =
{
	if (hitent.takedamage) 
	{		
		hitent.wrenchhitme = kind != MVR_GREATSWORD;

		SpawnBlood(org, dir, 60);

		FX_Impact(FX_BLOOD, org, dir);

		if (hitent.classname == "monster_zombie") //keep zombies Unbonkable
			T_Damage(hitent, self, self, 59, DMGTYPE_MELEE, kind == MVR_GREATSWORD);
		else	
			T_Damage(hitent, self, self, kind == MVR_MACE ? 68 : 60, DMGTYPE_MELEE, kind == MVR_GREATSWORD);
		
		//johnfitz -- make clank sound when hitting brushmodels
		if (hitent.movetype == MOVETYPE_PUSH || hitent.movetype == MOVETYPE_NONE)
			sound_wrench_hit_world(1);

		if ((hitent.flags & FL_MONSTER) || (hitent.classname == "player"))
		{	
			sound_wrench_hit_enemy(1);
					
			if (kind != MVR_GREATSWORD && (hitent.movetype == MOVETYPE_STEP || hitent.movetype == MOVETYPE_WALK) && 
				// don't swat bosses or other non-standard-sized enemies around
				hitent.maxs_x <= 32 && hitent.health > 0 && hitent.type != "boss")
			{
				local vector toss;
				toss = v_forward;
				toss_z = 0;
				toss = normalize(toss) * 200;
				toss_z = 150;
				hitent.origin_z = hitent.origin_z + 1;
				hitent.velocity = toss;
				hitent.flags = not(hitent.flags, FL_ONGROUND);
			}	
		}
		//johnfitz

		if (hitent.flags & FL_MONSTER)
		{
			if (hitent.type == "zombie")
				zombie_knockdown(hitent);
			
			sound_wrench_hit_enemy(1);
		}
		else
		{
			sound (self, CHAN_WEAPON, "zombie/z_hit.wav", 1, ATTN_IDLE);
			sound_wrench_hit_enemy(1);
		}
				
		// do knockback with a quad
		if (has_quad(self))
		{
			if (kind != MVR_GREATSWORD && (hitent.movetype == MOVETYPE_STEP || hitent.movetype == MOVETYPE_WALK) && 
				// don't swat bosses or other non-standard-sized enemies around
				hitent.maxs_x <= 32 && hitent.health > 0 && hitent.type != "boss")
			{
				toss = v_forward;
				toss_z = 0;
				toss = normalize(toss) * 800;
				toss_z = 150;
				hitent.origin_z = hitent.origin_z + 1;
				hitent.velocity = toss;
				hitent.flags = not(hitent.flags, FL_ONGROUND);
			}
		}
	}
	else	{	// hit wall
		sound (self, CHAN_WEAPON, "player/axhit2.wav", 0.2, ATTN_NORM);
		sound_wrench_hit_world(0.8);
		
		FX_Impact(FX_SPARK, org, dir);

		gunshot(org);
	}
}
.vector wrench_last_grip, wrench_last_tip, wrench_last_origin;
.float vryaw, wrench_last_yaw, wrench_sample, wrench_started, wrench_moving;
.float wrench_swinging, wrench_stroke_distance;

void(entity state, float kind, vector grip, vector tip, vector motion) MVR_WrenchContact =
{
    traceline2(grip, tip, self, 2560);
    if (trace_fraction == 1 || trace_startsolid) return;
    entity target = trace_ent;
    if (kind == MVR_MACE && target.takedamage && state.melee_hit) return;
    vector contact = trace_endpos;
    // Each player's swing owns its contacts, including a single contact for the world.
    entity mark = world;
    while ((mark = find(mark, classname, "mvr_wrench_contact"))) {
        if (mark.owner == state && mark.melee_kind == kind && mark.enemy == target && mark.ltime == state.wrench_started)
            return;
    }
    if (target.takedamage) state.melee_hit = TRUE;
    mark = spawn();
    mark.classname = "mvr_wrench_contact";
    mark.owner = state;
    mark.melee_kind = kind;
    mark.enemy = target;
    mark.ltime = state.wrench_started;
    mark.think = SUB_Remove;
    mark.nextthink = time + 0.8;

    haptic(state == self, 0, 0.06, 0, 0.55);
    self.show_hostile = time + 1;
    makevectors(vectoangles(motion));
    hitwrench(target, contact, motion * 20, kind);
}

void(entity state, float kind, vector grip, vector tip) MVR_MeleeSwing =
{
    float main = state == self;
    if (MVR_Carrying(!main)) {
        if (!weapondrawnpose(self, main, 2)) {
            state.wrench_sample = state.wrench_swinging = 0;
            return;
        }
        grip = weapondrawnpose(self, main, 0);
        tip = weapondrawnpose(self, main, 3);
    }
    vector velocity = main ? self.handvel : self.offhandvel;
    // A missing muzzle vertex can report the grip or the zero vector.
    if (tip == '0 0 0' || vlen(tip - grip) < 4 || vlen(tip - grip) > 64) {
        makevectors(main ? self.handrot : self.offhandrot);
        if (kind == MVR_GREATSWORD) tip = grip + v_up * 38;
        else if (kind == MVR_MACE) tip = grip + v_up * 20;
        else tip = grip + v_forward * 6 + v_up * 16;
    }
    vector previous_tip = state.wrench_last_tip;
    vector previous_grip = state.wrench_last_grip;
    vector step = tip - previous_tip;
    vector body_step = self.origin - state.wrench_last_origin;
    float elapsed = time - state.wrench_sample;
    float reset = !state.wrench_sample || elapsed > 0.12 ||
        vlen(step) > 48 || vlen(body_step) > 32 || fabs(self.vryaw - state.wrench_last_yaw) > 15;
    if (!reset && tip == previous_tip && grip == previous_grip) {
        // Several server ticks can share one tracking sample.
        if (time - state.wrench_moving > 0.09) {
            state.wrench_swinging = FALSE;
            state.wrench_stroke_distance = 0;
        }
        return;
    }
    state.wrench_sample = time;
    state.wrench_last_tip = tip;
    state.wrench_last_grip = grip;
    state.wrench_last_origin = self.origin;
    state.wrench_last_yaw = self.vryaw;
    if (reset || elapsed <= 0 || vlen(tip - grip) < 4) {
        state.wrench_stroke_distance = 0;
        state.wrench_swinging = FALSE;
        return;
    }

    vector swing = step - body_step;
    float units_per_metre = 26.246719 * max(0.01, cvar("vr_world_scale"));
    float distance = vlen(swing) / units_per_metre;
    float tip_speed = distance / elapsed;
    if (tip_speed < 1 || vlen(velocity) < 0.35) {
        state.wrench_stroke_distance = 0;
        if (time - state.wrench_moving > 0.09) state.wrench_swinging = FALSE;
        return;
    }
    state.wrench_moving = time;
    if (!state.wrench_swinging) {
        if (tip_speed < 1.75 || vlen(velocity) < 0.65) {
            state.wrench_stroke_distance = 0;
            return;
        }
        state.wrench_stroke_distance += distance;
        if (state.wrench_stroke_distance < 0.08 || time < state.wrench_started + 0.35) return;
        state.wrench_swinging = TRUE;
        state.melee_hit = FALSE;
        state.wrench_started = time;

        sound(self, CHAN_OTHER, "impact/wrench_swing.wav", 1, ATTN_NORM);
        SuperDamageSound();
        SUB_CallAsSelf(player_wrench1, self.animcontroller);
    }


    if (time - state.wrench_started > 0.35) return;

    // Sweep the length of the wrench through successive poses, stopping each
    // ray at its first obstruction. A later part of the arc may reach another foe.
    float steps = max(1, ceil(max(vlen(step), vlen(grip - previous_grip)) / 3));
    vector direction = normalize(swing);
    for (float i = 1; i <= steps; i++) {
        float t = i / steps;
        MVR_WrenchContact(state, kind, previous_grip + (grip - previous_grip) * t,
            previous_tip + step * t, direction);
    }
}

void() MVR_WrenchFrame =
{
    if ((self.weapon != IT_AXE && !MVR_MeleeKind(self.weapon)) || !(self.vrbits0 & MVR_TRACKED)) {
        if (self.weapon == IT_AXE && self.weaponmodel == "progs/v_mvrwrench.mdl") {
            self.weaponmodel = "progs/v_wrench.mdl";
            if (!(self.vrbits0 & MVR_TRACKED) && self.weapon == IT_AXE && has_berserk(self)) self.weaponmodel = "progs/v_berserk.mdl";
            weaponanim_draw_wrench();
        }
        self.wrench_sample = self.wrench_swinging = 0;
        return;
    }

    // Tracking can arrive after the initial weapon selection at spawn.
    if (self.weaponmodel != MVR_MeleeModel(MVR_MeleeKind(self.weapon))) {
        self.weaponmodel = MVR_MeleeModel(MVR_MeleeKind(self.weapon));
        self.weaponframe = 0;
        self.think = SUB_Null;
        self.wrench_sample = 0;
    }

    MVR_MeleeSwing(self, MVR_MeleeKind(self.weapon), self.handpos, self.muzzlepos);
}
