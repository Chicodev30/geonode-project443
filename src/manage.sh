#!/bin/bash

set -e

if [ -f "$HOME/.override_env" ]; then
	. "$HOME/.override_env"
fi

exec /usr/bin/python /usr/src/my_geonode_443/manage.py "$@"