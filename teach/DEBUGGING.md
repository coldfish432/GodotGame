# Debugging from real runs

## The leash test says the enemy woke outside its territory

The first solution run failed the wall and leash assertions. Moving the static wall and the player into range on the same tick let the enemy see through the previous physics layout. Waiting for the wall alone still left the player inside range when removing it. Move both actors outside the leash before lifting the wall. In ex1_activation.gd the wall settles for two ticks while the player is outside perception. Re-run the test and check all four lines.

## An orange box crosses a grey cell

The starter returns just the start and goal. Lab 2 reaches the goal but fails “Direct movement cuts through a blocked cell.” Inspect successive cells. Each difference must have Manhattan length one. Reconstruct the predecessor chain and reverse it before following it. The second obstacle map checks whether the accumulated cost was included.

## The meter still reads 100 after two seconds

The starter drain stub leaves the meter unchanged. ex3_aggro expects 70 at each physics rate. Track seconds as the sum of delta. A per-call subtraction loses different totals at 30 and 120 Hz. The projectile and squad rules are deliberately absent in this lab.

## The overlay disappeared during level setup

The first F3 run returned “previously freed”. GameManager clears direct MeshInstance3D children on field rebuild. The debug container now owns the drawing child. Re-run test_a9_overlay.gd and verify both traces contain 300 ticks.

## The player stands still in the input recording

The pilot accepted F3 but recorded the same player coordinates. Viewport forwarding carried coordinates while the global mouse button was never pressed. The retry also feeds the button to Input.parse_input_event. Compare the first and third second in the input log.
