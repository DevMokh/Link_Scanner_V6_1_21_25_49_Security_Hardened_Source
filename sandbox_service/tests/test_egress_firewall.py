from pathlib import Path


SCRIPT = Path(__file__).resolve().parents[1] / "deploy" / "block-private-egress.sh"
SOURCE = SCRIPT.read_text(encoding="utf-8")


def test_ipv4_private_egress_is_filtered_in_docker_user_chain():
    assert 'iptables -C DOCKER-USER -s "$IP" -d "$CIDR" -j DROP' in SOURCE
    assert 'iptables -I DOCKER-USER 1 -s "$IP" -d "$CIDR" -j DROP' in SOURCE


def test_ipv4_container_to_host_traffic_is_filtered_in_input_chain():
    assert 'iptables -C INPUT -s "$IP" -m conntrack --ctstate NEW -j DROP' in SOURCE
    assert 'iptables -I INPUT 1 -s "$IP" -m conntrack --ctstate NEW -j DROP' in SOURCE


def test_ipv6_private_egress_is_filtered_in_docker_user_chain():
    assert 'ip6tables -C DOCKER-USER -s "$IP6" -d "$CIDR" -j DROP' in SOURCE
    assert 'ip6tables -I DOCKER-USER 1 -s "$IP6" -d "$CIDR" -j DROP' in SOURCE


def test_ipv6_container_to_host_traffic_is_filtered_in_input_chain():
    assert 'ip6tables -C INPUT -s "$IP6" -m conntrack --ctstate NEW -j DROP' in SOURCE
    assert 'ip6tables -I INPUT 1 -s "$IP6" -m conntrack --ctstate NEW -j DROP' in SOURCE


def test_firewall_script_fails_closed_when_required_chains_are_missing():
    assert 'DOCKER-USER chain is unavailable' in SOURCE
    assert 'Host INPUT chain is unavailable' in SOURCE
    assert 'IPv6 INPUT chain is unavailable' in SOURCE


def test_firewall_helper_builds_dual_stack_rules_without_root(tmp_path):
    import os
    import subprocess

    bindir = tmp_path / "bin"
    bindir.mkdir()
    log = tmp_path / "commands.log"
    docker = bindir / "docker"
    docker.write_text(
        "#!/bin/sh\n"
        "case \"$3\" in\n"
        "  *IPv6Address*) printf '%s\\n' 'fd12:3456::5' ;;\n"
        "  *) printf '%s\\n' '172.19.0.5' ;;\n"
        "esac\n",
        encoding="utf-8",
    )
    for name in ("iptables", "ip6tables"):
        tool = bindir / name
        tool.write_text(
            "#!/bin/sh\n"
            "printf '%s %s\\n' \"$(basename \"$0\")\" \"$*\" >> \"$MOCK_LOG\"\n"
            "case \"$1\" in\n"
            "  -nL) exit 0 ;;\n"
            "  -C) exit 1 ;;\n"
            "  -I) exit 0 ;;\n"
            "esac\n"
            "exit 2\n",
            encoding="utf-8",
        )
        tool.chmod(0o755)
    docker.chmod(0o755)
    env = os.environ.copy()
    env["PATH"] = f"{bindir}:{env['PATH']}"
    env["MOCK_LOG"] = str(log)
    result = subprocess.run(
        ["bash", str(SCRIPT)], env=env, capture_output=True, text=True, check=False
    )
    assert result.returncode == 0, result.stderr
    commands = log.read_text(encoding="utf-8")
    assert 'iptables -I INPUT 1 -s 172.19.0.5 -m conntrack --ctstate NEW -j DROP' in commands
    assert 'ip6tables -I INPUT 1 -s fd12:3456::5 -m conntrack --ctstate NEW -j DROP' in commands
    assert 'iptables -I DOCKER-USER 1 -s 172.19.0.5 -d 10.0.0.0/8 -j DROP' in commands
    assert 'ip6tables -I DOCKER-USER 1 -s fd12:3456::5 -d 64:ff9b::/96 -j DROP' in commands
