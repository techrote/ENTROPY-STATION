//! Deterministic scheduling regression for the actual private pipeline join.
//! Installed only under cfg(test); never part of a Godot native package.
use super::PhysicsPipeline;
use crate::dynamics::{IntegrationParameters, RigidBodySet};
use crate::geometry::{BroadPhaseBvh, ColliderBuilder, ColliderChanges, ColliderSet, DeferredBvhOptimize};
use crate::math::{Real, Vector};
use std::{eprintln, format, string::String, vec::Vec};
use std::sync::{Arc, atomic::{AtomicBool, Ordering}, mpsc};
use std::time::{Duration, Instant};

// Build a real optimizer task through two ordinary broad-phase updates. The
// fixture does not forge a task, set internal optimizer flags, or mock the join.
fn deferred_fixture() -> (BroadPhaseBvh, DeferredBvhOptimize, String) {
    let mut broad = BroadPhaseBvh::new();
    let mut colliders = ColliderSet::new();
    let bodies = RigidBodySet::new();
    let params = IntegrationParameters::default();
    let mut handles = Vec::new();
    for i in 0..32 {
        handles.push(colliders.insert(ColliderBuilder::ball(0.5)
            .translation(Vector::X * (i as Real * 3.0))));
    }
    let mut events = Vec::new();
    broad.update(&params, &colliders, &bodies, &handles, &[], &mut events);
    for (i, handle) in handles.iter().enumerate() {
        colliders[*handle].set_translation(Vector::X * (i as Real * 3.0 + 1.0));
        colliders[*handle].changes = ColliderChanges::POSITION;
    }
    broad.update(&params, &colliders, &bodies, &handles, &[], &mut events);
    let mut expected = broad.clone();
    let mut reference_task = expected.take_deferred_optimize().expect("fixture must defer a real optimizer");
    reference_task.run();
    expected.finish_deferred_optimize(reference_task);
    let expected_tree = format!("{:?}", expected.tree);
    let task = broad.take_deferred_optimize().expect("fixture must retain its real optimizer");
    assert_eq!(broad.tree.leaf_count(), 0, "optimizer temporarily owns the tree");
    (broad, task, expected_tree)
}

fn owner_queue_progress(workers: usize) {
    let (mut broad, mut task, expected) = deferred_fixture();
    let release = Arc::new(AtomicBool::new(false));
    let release_watchdog = release.clone();
    let (complete_tx, complete_rx) = mpsc::channel();
    let worker = std::thread::spawn(move || {
        let pool = rayon::ThreadPoolBuilder::new().num_threads(workers).build().unwrap();
        pool.install(|| {
            // Occupy each peer before enqueuing the optimizer. This models a
            // temporarily unavailable peer and deterministically leaves the
            // task owned by the worker that is about to join it.
            let (started_tx, started_rx) = mpsc::channel();
            for _ in 1..workers {
                let started_tx = started_tx.clone();
                let release = release.clone();
                rayon::spawn(move || {
                    started_tx.send(()).unwrap();
                    while !release.load(Ordering::Acquire) {
                        std::thread::sleep(Duration::from_millis(1));
                    }
                });
            }
            for _ in 1..workers { started_rx.recv().unwrap(); }
            let (tx, rx) = mpsc::channel();
            rayon::spawn(move || { task.run(); tx.send(task).unwrap(); });
            assert_eq!(pool.current_thread_has_pending_tasks(), Some(true));
            let mut pipeline = PhysicsPipeline::new();
            *pipeline.deferred_bvh.get_mut().unwrap() = Some(rx);
            let started = Instant::now();
            pipeline.join_deferred_bvh_optimize(&mut broad);
            assert_eq!(format!("{:?}", broad.tree), expected,
                "cooperative waiting must retain the exact optimized native tree");
            release.store(true, Ordering::Release);
            complete_tx.send(started.elapsed()).unwrap();
        });
    });
    let completed_before_release = complete_rx.recv_timeout(Duration::from_secs(2));
    // Release a blocked control cleanly before asserting; the old join must
    // fail the bounded progress check instead of hanging cargo test forever.
    release_watchdog.store(true, Ordering::Release);
    if workers == 1 && completed_before_release.is_err() {
        // No peer exists to recover a blocked one-worker control. Its thread
        // is intentionally left to process teardown after the assertion.
    } else {
        worker.join().unwrap();
    }
    assert!(completed_before_release.is_ok(),
        "actual deferred-BVH join could not execute its own queued task with {workers} worker(s)");
    eprintln!("ES_BVH_JOIN005 workers={workers} optimized_tree_equal=true elapsed={:?}", completed_before_release.unwrap());
}

#[test]
fn entropy_join_owner_queue_two_workers() { owner_queue_progress(2); }

#[test]
fn entropy_join_already_completed_task_restores_identical_tree() {
    let (mut broad, mut task, expected) = deferred_fixture();
    task.run();
    let (tx, rx) = mpsc::channel(); tx.send(task).unwrap();
    let mut pipeline = PhysicsPipeline::new();
    *pipeline.deferred_bvh.get_mut().unwrap() = Some(rx);
    pipeline.join_deferred_bvh_optimize(&mut broad);
    assert_eq!(format!("{:?}", broad.tree), expected);
}

#[test]
fn entropy_join_external_caller_restores_identical_tree() {
    let (mut broad, mut task, expected) = deferred_fixture();
    let (tx, rx) = mpsc::channel();
    let producer = std::thread::spawn(move || { task.run(); tx.send(task).unwrap(); });
    let mut pipeline = PhysicsPipeline::new();
    *pipeline.deferred_bvh.get_mut().unwrap() = Some(rx);
    pipeline.join_deferred_bvh_optimize(&mut broad);
    producer.join().unwrap();
    assert_eq!(format!("{:?}", broad.tree), expected);
}

#[test]
#[should_panic(expected = "the deferred BVH optimization task died")]
fn entropy_join_disconnection_remains_a_failure() {
    let (tx, rx) = mpsc::channel(); drop(tx);
    let mut pipeline = PhysicsPipeline::new();
    *pipeline.deferred_bvh.get_mut().unwrap() = Some(rx);
    pipeline.join_deferred_bvh_optimize(&mut BroadPhaseBvh::new());
}
