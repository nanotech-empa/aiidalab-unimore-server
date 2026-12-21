"""Eseguire con verdi run nel solo profilo pilota."""
from aiida import orm, engine
from aiida.common.exceptions import NotExistent
import time
from aiida.plugins import CalculationFactory
computer = orm.load_computer('unimore-cluster')
assert computer.scheduler_type == 'core.slurm' and computer.transport_type == 'core.ssh'
local = orm.load_computer('localhost')
assert local.hostname == 'localhost' and local.scheduler_type == 'core.direct'
if local.get_default_mpiprocs_per_machine() != 2:
    local.set_default_mpiprocs_per_machine(2)
try:
    code = orm.load_code("test-add@unimore-cluster")
except NotExistent:
    code = orm.InstalledCode(label='test-add',computer=computer,filepath_executable='/bin/bash',
                             default_calc_job_plugin='core.arithmetic.add').store()
calc = CalculationFactory("core.arithmetic.add")
node = engine.submit(calc, code=code, x=orm.Int(20), y=orm.Int(22),
    metadata={"label":"UNIMORE | test SSH Slurm","options":{"queue_name":"cpu",
    "resources":{"num_machines":1,"num_mpiprocs_per_machine":1},
    "max_wallclock_seconds":120,"withmpi":False}})
uuid = node.uuid
del node
print('Inviato al daemon', uuid, flush=True)
for attempt in range(90):
    if orm.load_node(uuid).is_terminated:
        break
    time.sleep(2)
node = orm.load_node(uuid)
outputs = node.outputs
print("AiiDA UUID",node.uuid,"Slurm ID",node.get_job_id(),"Exit",node.exit_status,flush=True)
assert node.is_finished_ok and node.get_job_id()
assert outputs['sum'].value == 42
print("Risultato recuperato",outputs['sum'].value)
