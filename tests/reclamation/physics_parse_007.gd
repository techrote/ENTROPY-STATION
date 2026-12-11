extends SceneTree
const Fleet=preload("res://scripts/reclamation/actors/actor_fleet.gd")
func _initialize():
 var fleet=Fleet.new()
 root.add_child(fleet)
 for family in ["spacecraft","drone","gyrocrate","buggy"]:
  var body=fleet.spawn_actor(family,family,Transform2D(0,Vector2(1000,1000)))
  print(family," ",body!=null)
 call_deferred("_finish")
func _finish():
 await physics_frame
 quit()
