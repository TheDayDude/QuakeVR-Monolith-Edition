// Spiker only. Use the rendered magazine's bounds in weapon-local Quake units.
.vector mag_previous;
.float mag_sample_until, mag_touching, mag_reapproach, mag_low;

void(entity mag) MVR_ResetMagContact =
{
    mag.mag_sample_until = mag.mag_touching = mag.mag_reapproach = FALSE;
}

// Require a separate insertion motion after knocking the old magazine out.
float(entity mag, vector delta) MVR_SpikerMagApproach =
{
    if (!mag.mag_reapproach) return TRUE;
    float height = delta*v_up;
    mag.mag_low = min(mag.mag_low, height);
    if (vlen(delta) > 4.5 || (mag.mag_low < -1 && height > mag.mag_low + 0.75))
        mag.mag_reapproach = FALSE;
    return !mag.mag_reapproach;
}

vector(vector d) MVR_MagLocal = { return [d*v_forward, d*v_right, d*v_up]; }

// Sweep two oriented boxes between samples, so a fast swipe can't skip
// through the narrow side. The held box follows the existing wrist spring.
// Returns the impulse to add to the departing magazine, or zero if seated.
vector(entity mag, vector palm, vector well) MVR_SpikerMagPush =
{
    // Measured from the Spiker's loaded and empty poses and the loose model.
    vector center = '-0.08 -0.1 1.13', halfsize = '1.93 0.56 3';
    if (!cvar("vr_reload_mag_collide") || !cvar("vr_held_collide")) {
        MVR_ResetMagContact(mag);
        return '0 0 0';
    }
    vector f = mag.mvr_held_ammo_forward, u = mag.mvr_held_ammo_up;
    if (f == '0 0 0') return '0 0 0';
    vector r = CrossProduct(f,u);
    vector pos = MVR_MagLocal(palm - well + 0.36*f + 1.15*u) - center;
    vector start = mag.mag_previous;
    if (!mag.mag_sample_until || time > mag.mag_sample_until || vlen(pos-start) > 16) {
        start = pos;
        mag.mag_touching = FALSE;
    }
    mag.mag_sample_until = time + 0.1;
    mag.mag_previous = pos;
    vector step = pos-start;
    vector impulse = '0 0 0';
    if (vlensqr(pos) > 100 && vlensqr(start) > 100 && start*pos > 100) {
        mag.mag_touching = FALSE;
        return impulse;
    }

    // Intersect the time intervals for the six face normals and nine
    // edge cross products (separating axis test). Retain the entry face
    // when crossing the entire box in one frame.
    vector axes[6];
    axes[0] = '1 0 0'; axes[1] = '0 1 0'; axes[2] = '0 0 1';
    axes[3] = MVR_MagLocal(f); axes[4] = MVR_MagLocal(r); axes[5] = MVR_MagLocal(u);
    float enter = 0, leave = 1, least = 100;
    vector normal, nearest;
    for (float i = 0; i < 15; i++) {
        vector axis;
        if (i < 6) axis = axes[i];
        else {
            axis = CrossProduct(axes[floor((i-6)/3)], axes[3 + mod(i,3)]);
            if (vlensqr(axis) < 0.00001) continue;
            axis = normalize(axis);
        }
        float span = halfsize*vabs(axis) +
            halfsize*vabs([axis*axes[3], axis*axes[4], axis*axes[5]]);
        float x = start*axis, dx = step*axis;
        float gap = span - fabs(x);
        if (gap < least) {
            least = gap;
            nearest = x < 0 ? -axis : axis;
        }
        if (fabs(dx) < 0.0001) {
            if (gap < 0) { mag.mag_touching = FALSE; return impulse; }
            continue;
        }
        float first = (-span-x)/dx, last = (span-x)/dx;
        if (min(first,last) > enter) {
            enter = min(first,last);
            normal = dx < 0 ? axis : -axis;
        }
        leave = min(leave,max(first,last));
        if (enter > leave) { mag.mag_touching = FALSE; return impulse; }
    }
    if (enter == 0) normal = nearest;
    float inward = -(step*normal);
    float depth = enter > 0 ? inward*(1-enter) : least + inward;
    if (depth <= 0) { mag.mag_touching = FALSE; return impulse; }
    vector world_normal = normal_x*v_forward + normal_y*v_right + normal_z*v_up;
    if (!mag.mag_touching) {
        haptic(0,0,0.035,0,0.35);
        haptic(1,0,0.035,0,0.35);
    }
    mag.mag_touching = TRUE;
    // Resting against the surface or sliding along it cannot pop the mag.
    setorigin(mag, palm + world_normal*min(depth, 2));
    if (inward <= 0.001 || depth < 0.35) return impulse;

    mag.mag_reapproach = TRUE;
    mag.mag_low = (palm-well)*v_up;
    float speed = min(110, max(35, inward/max(frametime,0.008)));
    // A push from below must still let the released magazine fall clear.
    impulse = -world_normal*speed;
    return impulse - max(0, impulse*v_up + 8)*v_up;
}
