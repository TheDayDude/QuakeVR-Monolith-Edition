//=============================================================================================
// Blood Gem
//=============================================================================================
/*
	The Invoker
	{0-111}
	v_invoker
	
	0  idle
	1-10  draw > idle
	95-109  idle loop
	11-(66)-110  charge (fire) > idle
	
	MD3
	v_invoker_gloves
	v_invoker
*/
//=============================================================================================

.vector v_viewangle;
.float invoker_phase, invoker_start;

// Frames 11..66 charge, 67..110 recover after firing.
void() MVR_InvokerFrame =
{
    if (!self.invoker_phase) {
        if (!self.button0 || self.attackpressed) return;
        if (self.ammo_cells < 1) {
            MVR_DryFire(TRUE);
            return;
        }
        self.think = SUB_Null;
        self.invoker_phase = 1;
        self.invoker_start = time;
        self.weaponframe = 11;
        sound(self, CHAN_WEAPON, "invoker/magic21.wav", 1, ATTN_NORM);
    }
    float elapsed = floor((time - self.invoker_start) * 40);
    if (self.invoker_phase == 1) {
        if (self.button0) {
            float frame = min(66, 11 + elapsed);
            if (self.weaponframe < 66 && frame == 66)
                sound(self, CHAN_WEAPON, "invoker/energy_charge.wav", 1, ATTN_NORM);
            self.weaponframe = frame;
            return;
        }
        if (self.weaponframe == 66 && self.ammo_cells >= 1) {
            self.currentammo = self.ammo_cells = self.ammo_cells - 1;
            self.effects |= EF_MUZZLEFLASH;
            self.show_hostile = time + 1;
            SuperDamageSound();
            W_FireInvoker();
            self.invoker_phase = 3;
            self.invoker_start = time;
        } else {
            self.invoker_phase = 2;
            self.invoker_start = time + (self.weaponframe - 11) * 0.025;
        }
    }
    if (self.invoker_phase == 2) {
        self.weaponframe = 11 + ceil((self.invoker_start - time) * 40);
        if (self.weaponframe > 11) return;
    } else {
        self.weaponframe = 67 + floor((time - self.invoker_start) * 40);
        if (self.weaponframe < 110) return;
    }
    self.invoker_phase = 0;
    weaponanim_idle_invoker();
}

float() weaponanim_invoker = 
{
	if (self.attack_finished > time)
		return FALSE;

	if (self.weaponframe >= 11 && self.weaponframe <= 94)
		return FALSE;

	if (W_CheckWeapon(self.weapon, self) != WEAPONSTAT_AVAILABLE)
	{
		W_ChangeWeapon(W_BestWeapon(), FALSE);
		return FALSE;
	}
	
	sound (self, CHAN_AUTO, "invoker/magic21.wav", 1, ATTN_NORM);
	sound (self, CHAN_AUTO, "invoker/magic26.wav", 1, ATTN_NORM);
		
	self.weaponframe = 11;
	self.think = weaponanim_invoker_loop;
	self.nextthink = time + 0.025;
	
	return TRUE;
	
	// Invoker Charge Time to Fire = 1.4 seconds, 40fps = 56 frames
	// Invoker Total Time Cooldown = 2.1 seconds, 40fps = 84 frames
	// Invoker weapon change lock (~80% charge)
}
//=============================================================================================

void() weaponanim_invoker_loop = 
{
	if (intermission) return;
	
	if (self.weaponframe == 26)	sound (self, CHAN_AUTO, "invoker/magic07.wav", 1, ATTN_NORM);
	
	if (self.weaponframe == 64)	sound (self, CHAN_AUTO, "invoker/energy_charge.wav", 1, ATTN_NORM);
	
	if (self.weaponframe >= 50 && self.weaponframe <= 95){
		self.customflags |= CFL_WEAPONLOCK;
		//dprint("locked\n");
	}
	else
		self.customflags &~= CFL_WEAPONLOCK;

	if (self.weaponframe == 66)
	{		
		self.currentammo = self.ammo_cells = self.ammo_cells - 1;
		self.effects = self.effects | EF_MUZZLEFLASH;

		SuperDamageSound();
		W_FireInvoker();
		
		self.attack_finished = time + 0.7;
		
		self.weaponframe++;
	}

	if (self.weaponframe >= 110)	// added post-fire + ready to fire --> idle padding
	{
		weaponanim_idle_invoker();
		return;
	}	
	else	self.weaponframe++;

	self.think = weaponanim_invoker_loop;
	self.nextthink = time + 0.025;
}
//=============================================================================================

void() weaponanim_draw_invoker =
{		
	sound (self, CHAN_AUTO, "misc/draw1.wav", 0.1, ATTN_NORM);
	
	self.weaponframe = 1;
	
	self.think = weaponanim_draw_invoker_loop;
	self.nextthink = time + 0.033;
}

void() weaponanim_draw_invoker_loop =
{
	if (self.weaponframe >= 9)
	{
		weaponanim_idle_invoker();
		return;
	}
	else 	self.weaponframe++;

	self.think = weaponanim_draw_invoker_loop;
	self.nextthink = time + 0.033;
}
//=============================================================================================

void() weaponanim_idle_invoker =
{	
	self.weaponframe = 95;
	
	self.think = weaponanim_idle_invoker_loop;
	self.nextthink = time + 0.1;
}

void() weaponanim_idle_invoker_loop =
{

	if (self.weaponframe >= 110)	//restart idle loop
	{
		weaponanim_idle_invoker();
		return;
	}
	else 	self.weaponframe++;

	self.think = weaponanim_idle_invoker_loop;
	self.nextthink = time + 0.1;
}
//=============================================================================================

void() W_FireInvoker =
{
	SUB_CallAsSelf(player_shot1, self.animcontroller);
	
	sound(self, CHAN_AUTO, "invoker/invoker_firerail.wav", 1, ATTN_NORM);
	
	sound(self, CHAN_AUTO, "invoker/magic08.wav", 1, ATTN_NORM);

	makevectors(self.v_angle);

	vector org = self.origin + self.view_ofs + (v_forward * 4);
	
	if (self.vrbits0 & MVR_TRACKED) {
        makevectors(self.handrot);
        org = self.handpos + v_up * 6;
        makevectors(self.shotrot);
    }
    vector dir = v_forward;
	vector up = v_up;
	vector right = v_right;

	invokerTrace(org + (up * 32) + (right * -32), dir, TRUE); // top left
	invokerTrace(org + (up * 32) + (right * 0), dir, TRUE); // top center
	invokerTrace(org + (up * 32) + (right * 32), dir, TRUE); // top right
	invokerTrace(org + (up * 0) + (right * -32), dir, TRUE); // center left
	invokerTrace(org + (up * 0) + (right * 0), dir, TRUE); // center
	invokerTrace(org + (up * 0) + (right * 32), dir, TRUE); // center right
	invokerTrace(org + (up * -32) + (right * -32), dir, TRUE); // bottom left
	invokerTrace(org + (up * -32) + (right * 0), dir, TRUE); // bottom center
	invokerTrace(org + (up * -32) + (right * 32), dir, TRUE); // bottom right

	// extra invisible traces to the sides of the crosshair to catch up rogue swarmers
	invokerTrace(org + (up * 0) + (right * -12), dir, FALSE); // left
	invokerTrace(org + (up * 0) + (right * -24), dir, FALSE); // left
	invokerTrace(org + (up * 0) + (right * 12), dir, FALSE); // right
	invokerTrace(org + (up * 0) + (right * 24), dir, FALSE); // right
}

void(vector org, vector dir, float drawTrail) invokerTrace =
{
	float timetoend;
	vector vel, loopsrc, destination, dir2, dir3;
	entity target_ent;
	
	
	destination = org + (dir * 8192);
	
	loopsrc = org;
	target_ent = self;
	
	vector neworg = org;
	while ( !timetoend )
	{
		traceline2(loopsrc, destination, target_ent, 0);
		if (trace_fraction != 1.0)
		{
			target_ent = trace_ent;

			neworg = trace_endpos - dir*4;

			if (target_ent.takedamage && target_ent != self)
			{
				float multiplier = MVR_HeadshotMultiplier(self, target_ent, trace_endpos);
				vel = dir + 2*trace_plane_normal;
				vel = vel * 200;

				SpawnBlood(neworg, vel*0.2, 400);
				
				FX_Impact(FX_CHAINS, neworg, dir);
				
				sound_invoker_impact(1);
				
				target_ent.effects = target_ent.effects | EF_MUZZLEFLASH;

				if (deathmatch != 0)
					T_Damage (target_ent, self, self, 333 * multiplier);
				else
					T_Damage (target_ent, self, self, 666 * multiplier);
				
				// ded
				if (target_ent && target_ent.health <= 0 && target_ent.flags & (FL_MONSTER | FL_CLIENT))
				{
					// if we have the right amount of health add some velocity if we're not gibbing
					if (!(target_ent.customflags & CFL_GIBBED))
					{
						
						target_ent.velocity = '0 0 175';
						// zero out the velocity and give it some z velocity so its off ground
						target_ent.flags = target_ent.flags - (target_ent.flags & FL_ONGROUND);
						// also set the flag
						
						// we don't want z velocity, so we're going to zero that out too.
						dir3 = BoundsCenter(self); // player
						dir3_z = 0;
						dir2 = target_ent.origin; // monster
						dir2_z = 0;
						dir2 = dir2 - dir3; // direction from player to monster
						dir2 = normalize(dir2);
						target_ent.velocity = target_ent.velocity + (dir2 * 400);
					}								
					// gibbed, so just let meat fly and call the invoked effect
					else
						FX_Invoked(target_ent.invokedmodel, target_ent.origin, dir, self.origin);
				}

				// Trace from inside of the hitted monster (vf)
				loopsrc = trace_endpos + (dir * 4);
			}
			else
			{
				if (drawTrail) gunshot(trace_endpos);
				timetoend = 1;
			}
		}
		else timetoend = 1;
	}

	if (drawTrail)
		drawInvokerTrail(self, org, trace_endpos);
};
//=============================================================================================

void(float invokerhit_volume) sound_invoker_impact =
{
	local float r = floor(random()*4);
	if 	(r == 0)	sound (self, CHAN_BODY, "invoker/energy_hit1.wav", invokerhit_volume, ATTN_NORM);
	else if (r == 1)	sound (self, CHAN_BODY, "invoker/energy_hit2.wav", invokerhit_volume, ATTN_NORM);
	else if (r == 2)	sound (self, CHAN_BODY, "invoker/energy_hit3.wav", invokerhit_volume, ATTN_NORM);
	else 			sound (self, CHAN_BODY, "invoker/energy_hit4.wav", invokerhit_volume, ATTN_NORM);
}
//=============================================================================================

void(entity pl, vector org, vector dest) drawInvokerTrail = 
{
	float len = vlen(dest - org);
	vector dir = normalize(dest - org);
	vector ang = vectoangles(dest - org);
	float ct = floor(len / 30);
	entity sg;
	entity prevsg;
	if (ct > 50) ct = 50; // clamp max to keep reasonable

	for (float i = 0; i < ct; i++) {
		sg = spawn();
		if (prevsg) prevsg.buddy = sg;

		setmodel(sg, "progs/proj_chain.mdl");
		setsize(sg, VEC_ORIGIN, VEC_ORIGIN);
		setorigin(sg, org + dir * 30 * i);

		sg.flags |= CFL_PROJECTILE;
		sg.classname = "lgsegment";
		sg.angles = ang;
		sg.angles_z = random() * 360;
		sg.owner = pl;

		sg.think = rail_fade;

		// farther segments tick slower
		sg.attack_finished = 0.02 + (i * 0.0001);

		sg.cnt = 4 + i;
		
		sg.nextthink = time + sg.attack_finished;
		sg.alpha = 0.9 ;//* (20 - i)/15;

		prevsg = sg;
	}

	if (sg) sg.effects |= EF_MUZZLEFLASH;
}
//=============================================================================================

void() rail_fade = 
{
	self.think = rail_fade;
	self.nextthink = time + self.attack_finished;

	//if (self.skin < 6)
	//	self.skin++;

	if (self.cnt >= 10)
		self.alpha = 0.9;
	else if (self.cnt == 9)
		self.alpha = 0.7;
	else if (self.cnt == 8)
		self.alpha = 0.5;
	else if (self.cnt == 7)
		self.alpha = 0.4;
	else if (self.cnt == 6)
		self.alpha = 0.3;
	else if (self.cnt == 5)
		self.alpha = 0.2;
	else if (self.cnt == 4)
		self.alpha = 0.15;
	else if (self.cnt == 3)
		self.alpha = 0.1;
	else if (self.cnt == 2)
		self.alpha = 0.07;
	else 
	{
		self.alpha = 0.05;
		self.think = SUB_Remove;
	}	
	
	self.cnt = self.cnt - 1;
};
