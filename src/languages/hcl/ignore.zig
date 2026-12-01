//! Default exclusions for HCL and Terraform dependencies and generated files.

pub const patterns =
    \\**/.terraform/
    \\**/.terraform.lock.hcl
    \\**/*.tfstate
    \\**/*.tfstate.*
    \\**/*.tfplan
;
