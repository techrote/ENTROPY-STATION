            // A deferred optimizer is Rayon work, potentially still queued on
            // this very worker. Blocking recv relinquishes neither that queue
            // nor the worker, so a sleeping/occupied peer can leave the task
            // unable to run. Preserve the original join point while helping
            // the pool make progress. No tree is consumed before its task ends.
            let task = loop {
                match rx.try_recv() {
                    Ok(task) => break task,
                    Err(std::sync::mpsc::TryRecvError::Disconnected) => {
                        panic!("the deferred BVH optimization task died");
                    }
                    Err(std::sync::mpsc::TryRecvError::Empty) => {
                        if rayon::yield_now() != Some(rayon::Yield::Executed) {
                            std::thread::yield_now();
                        }
                    }
                }
            };
