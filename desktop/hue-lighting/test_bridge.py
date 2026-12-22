import ipaddress
import tempfile
import unittest
from unittest.mock import patch
import bridge


class Bridge(unittest.TestCase):
    def test_connected_networks_skip_gateways_loopback_and_wide_ranges(self):
        table = ("Iface\tDestination\tGateway\tFlags\tRefCnt\tUse\tMetric\tMask\n"
                 "wlp12s0\t00000000\t01B2A8C0\t0003\t0\t0\t600\t00000000\n"
                 "wlp12s0\t00B2A8C0\t00000000\t0001\t0\t0\t600\t00FFFFFF\n"
                 "lo\t0000007F\t00000000\t0001\t0\t0\t0\t000000FF\n"
                 "docker0\t000011AC\t00000000\t0001\t0\t0\t0\t0000FFFF\n")
        with tempfile.NamedTemporaryFile('w') as route:
            route.write(table)
            route.flush()
            self.assertEqual(bridge.connected_networks(route.name),
                             [ipaddress.ip_network('192.168.178.0/24')])

    def test_discover_sends_username_only_to_recorded_bridge(self):
        ids = {'10.0.0.2': 'OTHER', '10.0.0.5': 'BRIDGE1'}
        with patch.object(bridge, 'public_id', side_effect=lambda host, _t: ids.get(host)), \
                patch.object(bridge, 'paired', return_value=True) as paired:
            match = bridge.discover('user', 'BRIDGE1', [ipaddress.ip_network('10.0.0.0/29')])
        self.assertEqual(match, ('10.0.0.5', 'BRIDGE1'))
        paired.assert_called_once_with('10.0.0.5', 'user')

    def test_discover_without_record_requires_pairing(self):
        with patch.object(bridge, 'public_id', side_effect=lambda host, _t: 'X' if host == '10.0.0.3' else None), \
                patch.object(bridge, 'paired', return_value=False):
            self.assertIsNone(bridge.discover('user', None, [ipaddress.ip_network('10.0.0.0/29')]))


if __name__ == '__main__':
    unittest.main()
