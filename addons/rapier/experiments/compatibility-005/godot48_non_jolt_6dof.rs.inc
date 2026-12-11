    // Godot 4.8 declares these two extension methods mandatory in its ABI, while
    // its PhysicsServer3D documentation explicitly scopes quaternion angular
    // targets to Jolt. Preserve Rapier's existing per-axis spring/motor behavior;
    // do not invent an unqualified quaternion-drive implementation here.
    fn generic_6dof_joint_set_angular_target_rotation(
        &mut self,
        _joint: Rid,
        _target_rotation: Quaternion,
    ) {
        godot_warn!(
            "ENTROPY Rapier 4.8 compatibility: quaternion 6DOF angular targets are unsupported \
             (Godot documents this interface as Jolt-only). Existing Rapier per-axis angular \
             spring equilibrium and motor parameters are unchanged."
        );
    }

    fn generic_6dof_joint_get_angular_target_rotation(&self, _joint: Rid) -> Quaternion {
        // Explicit documented result for non-Jolt backends, not a simulated drive.
        Quaternion::IDENTITY
    }

