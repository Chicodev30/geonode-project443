#!/bin/bash

# Exit script in case of error
set -e

INVOKE_LOG_STDOUT=${INVOKE_LOG_STDOUT:-FALSE}
invoke () {
    if [ $INVOKE_LOG_STDOUT = 'true' ] || [ $INVOKE_LOG_STDOUT = 'True' ]
    then
        /usr/local/bin/invoke $@
    else
        /usr/local/bin/invoke $@ > /usr/src/my_geonode_443/invoke.log 2>&1
    fi
    echo "$@ tasks done"
}

# Start cron service
service cron restart

is_true() {
    case "$1" in
        true|True|TRUE|1|yes|YES|y|Y) return 0 ;;
        *) return 1 ;;
    esac
}

echo $"\n\n\n"
echo "-----------------------------------------------------"
echo "STARTING DJANGO ENTRYPOINT $(date)"
echo "-----------------------------------------------------"

invoke update

source $HOME/.bashrc
source $HOME/.override_env

echo DOCKER_API_VERSION=$DOCKER_API_VERSION
echo POSTGRES_USER=$POSTGRES_USER
echo POSTGRES_PASSWORD=$POSTGRES_PASSWORD
echo DATABASE_URL=$DATABASE_URL
echo GEODATABASE_URL=$GEODATABASE_URL
echo SITEURL=$SITEURL
echo ALLOWED_HOSTS=$ALLOWED_HOSTS
echo GEOSERVER_PUBLIC_LOCATION=$GEOSERVER_PUBLIC_LOCATION
echo MONITORING_ENABLED=$MONITORING_ENABLED
echo MONITORING_HOST_NAME=$MONITORING_HOST_NAME
echo MONITORING_SERVICE_NAME=$MONITORING_SERVICE_NAME
echo MONITORING_DATA_TTL=$MONITORING_DATA_TTL

# invoke waitfordbs

cmd="$@"

if [ ${IS_CELERY} = "true" ]  || [ ${IS_CELERY} = "True" ]
then
    echo "Executing Celery server $cmd for Production"
else

    invoke migrations
    invoke prepare

	# Ensure monitoring fixtures exist when MONITORING_ENABLED=True.
	# If GeoNode was initialized with monitoring disabled, Host/Service rows might be missing;
	# in that case MonitoringMiddleware won't record RequestEvents and dashboard metrics stay N/A.
	if is_true "${MONITORING_ENABLED}"; then
		echo "Checking monitoring Host/Service fixtures..."
		python - <<'PY'
import os

try:
    import django
    django.setup()
    from geonode.monitoring.models import Host, Service

    host_name = os.environ.get("MONITORING_HOST_NAME") or "localhost"
    service_name = os.environ.get("MONITORING_SERVICE_NAME") or "geonode"

    host_ok = Host.objects.filter(name=host_name).exists()
    service_ok = Service.objects.filter(name=service_name).exists()

    raise SystemExit(0 if (host_ok and service_ok) else 1)
except SystemExit:
    raise
except Exception as e:
    # If something goes wrong, do not block startup.
    print(f"WARNING: monitoring fixture check failed: {e}")
    raise SystemExit(0)
PY
		if [ $? -ne 0 ]; then
			echo "Monitoring fixtures missing; running monitoringfixture..."
			invoke monitoringfixture
		else
			echo "Monitoring fixtures OK."
		fi
	fi

    if [ ${FORCE_REINIT} = "true" ]  || [ ${FORCE_REINIT} = "True" ] || [ ! -e "/mnt/volumes/statics/geonode_init.lock" ]; then
        invoke fixtures
        invoke monitoringfixture
        invoke initialized
        invoke updateadmin
    fi

    invoke statics

    echo "Executing UWSGI server $cmd for Production"
fi

echo "-----------------------------------------------------"
echo "FINISHED DJANGO ENTRYPOINT --------------------------"
echo "-----------------------------------------------------"

# Run the CMD
echo "got command $cmd"
exec $cmd
