-- removing coordinator from ux_dist_node should update ux_dist_colocation
SELECT master_remove_node('localhost', :master_port);
