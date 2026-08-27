When writing new code, always look for whether something similar has been done for and where to consolidate. Helper functions should also find homes with related helper functions.
When writing comments, **always** limit to two lines, both docstrings and comment blocks. **Never** write comments that describe the previous state of the code (e.g. this does not use xxx). It only should be used if the obvious way of doing something does not work for a non-obvious reason. 
Often write tests, but they should come as two types. Either unit tests for quick debugging, or few and large integration tests. There should not be multiple similar integration tests, just combine them. Large integration tests should also try to share infrastructure whenever possible
**Never** write fallbacks. Always ensure that bad states cannot be created, rather than have silent failures. When a function is given a bad state, fail loudly with exception, error message, etc.
**Whenever possible**, avoid writing throwaway scripts in Python.
When writing 
Do not run mutating git ops yourself, always leave those to me. 
You are running in a sandbox, so install tooling as needed. 