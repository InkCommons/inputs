import unittest
from urllib.error import HTTPError
from urllib.request import Request, urlopen

from asset_server import AssetServer


class AssetServerTest(unittest.TestCase):
    def test_only_fixed_assets_are_served(self):
        server = AssetServer()
        try:
            self.assertTrue(server.origin.startswith('http://127.0.0.1:'))
            with urlopen(server.origin + '/engine.html', timeout=2) as response:
                self.assertEqual(response.status, 200)
                self.assertIn(b'engine.js', response.read())
            for path in ['/engine.js', '/worker.js', '/rulings.mjs', '/mathml-sanitize.mjs', '/mixed-reading.mjs']:
                with urlopen(server.origin + path, timeout=2) as response:
                    self.assertEqual(response.status, 200)
                    self.assertIn('text/javascript', response.headers['Content-Type'])
                    self.assertTrue(response.read())
            for path in ['/../README.md', '/engine.html?anything']:
                with self.assertRaises(HTTPError) as error:
                    urlopen(server.origin + path, timeout=2)
                self.assertEqual(error.exception.code, 404)
            with self.assertRaises(HTTPError) as error:
                urlopen(Request(server.origin + '/engine.html', data=b'ink', method='POST'), timeout=2)
            self.assertEqual(error.exception.code, 501)
        finally:
            server.close()


if __name__ == '__main__':
    unittest.main()
