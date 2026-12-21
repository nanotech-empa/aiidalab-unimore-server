[[ -e connected ]] || { echo 'Run connect first'; exit 1; }
{
    echo "cat > /tmp/lab-job.py <<'PY'"
    cat "$REPO/guest/test-job.py"
    echo 'PY'
    echo 'verdi run /tmp/lab-job.py'
} | pod | tee last-test.log
uuid=$(awk '/^AiiDA UUID / {print $3}' last-test.log)
job_id=$(awk '/^AiiDA UUID / {print $6}' last-test.log)
[[ $job_id =~ ^[0-9]+$ && $uuid =~ ^[a-f0-9-]{36}$ ]]
printf '%s\n' "$uuid" > last-uuid
for i in {1..15}; do
    result=$(compute "sudo -u pilot sacct -nPX -j $job_id -o State,ExitCode")
    if [[ $result == 'COMPLETED|0:0' ]]; then echo "Slurm accounting OK"; break; fi
    sleep 2
done
[[ $result == 'COMPLETED|0:0' ]]
