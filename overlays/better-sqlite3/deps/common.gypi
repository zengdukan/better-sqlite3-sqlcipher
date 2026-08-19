{
  'variables': {
    'sqlite3%': '',
    'openssl_include%': '',
    'openssl_lib%': '',
  },
  'target_defaults': {
    'msvs_settings': {
      'VCCLCompilerTool': {
        'ExceptionHandling': 1,
      },
    },
    'conditions': [
      ['OS == "win"', {
        'defines': ['WIN32'],
      }],
    ],
    'configurations': {
      'Debug': {
        'defines!': ['NDEBUG'],
        'defines': ['DEBUG', '_DEBUG'],
        'cflags': ['-O0'],
        'msvs_settings': {
          'VCLinkerTool': { 'GenerateDebugInformation': 'true' },
        },
      },
      'Release': {
        'defines!': ['DEBUG', '_DEBUG'],
        'defines': ['NDEBUG'],
        'cflags': ['-O3'],
      },
    },
  },
}

