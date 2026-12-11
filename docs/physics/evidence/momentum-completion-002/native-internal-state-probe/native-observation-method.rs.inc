
    /// ES005 diagnostic-only observation. This method never changes native state.
    #[cfg(feature = "dim3")]
    pub fn experimental_internal_state_005(&self) -> (
        Option<[f64; 3]>, Option<[f64; 3]>, Option<[f64; 3]>, [bool; 2]
    ) {
        let angular = self.angular_momentum.map(|s| [s.world.x, s.world.y, s.world.z]);
        let linear = self.translation_state.map(|s| [s.momentum[0], s.momentum[1], s.momentum[2]]);
        let center = self.translation_state.map(|s| [s.center[0], s.center[1], s.center[2]]);
        let angular_valid = self.angular_momentum.is_some_and(|s|
            self.is_dynamic() && self.forces.gyroscopic_forces_enabled
            && self.is_rotation_locked() == [false; 3]
            && self.mprops.local_mprops.inv_principal_inertia.min_element() > 0.0
            && s.angular == self.vels.angvel && s.rotation == self.pos.position.rotation
            && s.principal == self.mprops.local_mprops.principal_inertia()
            && s.frame == self.mprops.local_mprops.principal_inertia_local_frame);
        let linear_valid = self.translation_state.is_some_and(|s|
            self.is_dynamic() && !self.is_soft_frame() && self.mass().is_finite() && self.mass() > 0.0
            && self.mprops.effective_inv_mass.min_element() > 0.0
            && s.velocity == self.vels.linvel && s.mass == self.mass()
            && s.expected_pose == self.pos.position && s.local_com == self.mprops.local_mprops.local_com);
        (angular, linear, center, [angular_valid, linear_valid])
    }
