# HelloID-Conn-Prov-Target-Moodle

> [!IMPORTANT]
> This repository contains the connector and configuration code only. The implementer is responsible to acquire the connection details such as username, password, certificate, etc. You might even need to sign a contract or agreement with the supplier before implementing this connector. Please contact the client's application manager to coordinate the connector requirements.

<p align="center">
  <img src="https://www.tools4ever.nl/connector-logos/moodle-logo.png" width="500">
</p>

## Table of contents

- [HelloID-Conn-Prov-Target-Moodle](#helloid-conn-prov-target-moodle)
  - [Table of contents](#table-of-contents)
  - [Introduction](#introduction)
  - [Supported features](#supported-features)
  - [Getting started](#getting-started)
    - [HelloID Icon URL](#helloid-icon-url)
    - [Requirements](#requirements)
    - [Add web service](#add-web-service)
    - [Manage token](#manage-token)
    - [Enable properties in the UI](#enable-properties-in-the-ui)
    - [Enable properties in the UI](#enable-properties-in-the-ui-1)
    - [Increase maximum number of users returned per page](#increase-maximum-number-of-users-returned-per-page)
    - [Connection settings](#connection-settings)
    - [Correlation configuration](#correlation-configuration)
    - [Field mapping](#field-mapping)
    - [Account Reference](#account-reference)
  - [Remarks](#remarks)
    - [Correlation](#correlation)
    - [Password](#password)
    - [DeletedAccounts](#deletedaccounts)
    - [Import script](#import-script)
  - [Development resources](#development-resources)
    - [API endpoints](#api-endpoints)
    - [API documentation](#api-documentation)
  - [Getting help](#getting-help)
  - [HelloID docs](#helloid-docs)

## Introduction

_HelloID-Conn-Prov-Target-Moodle_ is a _target_ connector. Moodle is an open source learning management system (LMS) that provides a platform for creating and managing online courses and educational resources. Moodle offers web services APIs that allow developers to access and integrate the functionality of Moodle with other applications and systems.

## Supported features

The following features are available:

| Feature                                   | Supported | Actions         | Remarks                       |
| ----------------------------------------- | --------- | --------------- | ----------------------------- |
| **Account Lifecycle**                     | ✅         | Create, Update, |                               |
| **Permissions**                           | ❌         |                 |                               |
| **Resources**                             | ❌         | -               |                               |
| **Entitlement Import: Accounts**          | ✅         | -               | No account access is imported |
| **Entitlement Import: Permissions**       | ❌         | -               |                               |
| **Governance Reconciliation Resolutions** | ❌         | -               |                               |

## Getting started

### HelloID Icon URL
URL of the icon used for the HelloID Provisioning target system.
```
https://raw.githubusercontent.com/Tools4everBV/HelloID-Conn-Prov-Target-Moodle/refs/heads/main/Icon.png
```

### Requirements

### Add web service

To add a new web service:

Go to the `Site administration > Server > Web Services > External services` section.

When creating a new web service, you will need to provide a name for the service, as well as a short description and choose which function or capabilities the service will have access to.

The HelloID connector uses the API functions listed in the [API endpoints](#api-endpoints) table.

### Manage token

To add a new token:

Go to the `Site administration > Server > Web Services > Manage tokens` section.

1. Click on the `Create token` button to create a new token.
3. Select the desired user and service, and provide a name for the token.
4. Click on the `Save changes` button to generate the token.

### Enable properties in the UI

Go to `Site administration > Users > Permissions > User policies` section. 

1. Locate the field labeled **Show user identity**.
2. Enable all fields that also exist in the fieldmapping.

### Enable properties in the UI

Go to `Site administration > Users > Permissions > User policies` section. 

1. Locate the field labeled **Show user identity**.
2. Enable all fields that also exist in the fieldmapping.

### Increase maximum number of users returned per page

Go to `Site administration > Users > Permissions > User policies` section. 

1. Locate the field labeled **Maximum users per page**.
2. Increase the number to a number that is higher than the total number of users in your Moodle environment.

> :exclamation: It's important to note that the specific steps for creating a web service and token may vary depending on the version of Moodle you are using, as well as any additional plugins or customizations you have installed on your site. It may be helpful to consult the documentation or support resources for your specific Moodle setup if you need more detailed instruction.

### Connection settings

The following settings are required to connect to the API.

| Setting | Description                     | Mandatory |
| ------- | ------------------------------- | --------- |
| Token   | The Token to connect to the API | Yes       |
| BaseUrl | The URL to the API              | Yes       |

### Correlation configuration

The correlation configuration is used to specify which properties will be used to match an existing account within _Moodle_ to a person in _HelloID_.

| Setting                   | Value                             |
| ------------------------- | --------------------------------- |
| Enable correlation        | `True`                            |
| Person correlation field  | `PersonContext.Person.ExternalId` |
| Account correlation field | `username`                        |

> [!TIP]
> _For more information on correlation, please refer to our correlation [documentation](https://docs.helloid.com/en/provisioning/target-systems/powershell-v2-target-systems/correlation.html) pages_.

### Field mapping

The field mapping can be imported by using the _fieldMapping.json_ file.

### Account Reference

The account reference is populated with the property `id` property from _Moodle_

## Remarks

### Correlation
- **Powershell V1 difference** The PowerShell v1 version of the Moodle connector used `email` as the correlation field. Since the v1 version mapped `externalId` to `username`, `username` has now been selected as the correlation field. If your implementation does not populate `username` with `externalId`, `email` can still be used in the correlation configuration. Both properties `email` and `username` can be used as correlation field.

### Password

- **Required:** The `password` property is required when creating a user and cannot be empty.

- **Password requirements:**
  - Be at least **14 characters** long.
  - Contain at least **one digit** (`0-9`).
  - Contain at least **one uppercase letter** (`A-Z`).
  - Not be based on a single dictionary word (e.g., `password`). Consider using multiple words or a passphrase instead.
  - Not contain repeated characters beyond the allowed limit.
  - Not be found in known online breached password collections.

### DeletedAccounts
- **Deleted accounts returned by the API**: When users are deleted through the Moodle UI, it may take some time before they are no longer returned by API `GET` requests. This delay can affect the behavior of the `update.ps1` and `import.ps1` scripts.

### Import script
- **Enable properties in the UI** The import script only works properly when some fields are enabled in the UI. Enable all fields that exist in the fieldmapping.

  - To update this setting, follow these steps:

    Go to `Site administration > Users > Permissions > User policies` section. 

    1. Locate the field labeled **Show user identity**.
    2. Enable all fields that also exist in the fieldmapping.

- **No pagination** The Moodle API documentation does not clearly explain how pagination works for the `core_user_search_identity` endpoint. As a workaround, set the **Maximum users per page** value to a number that is higher than the total number of users in your Moodle environment. This ensures that all users are returned in a single request.

  - To update this setting, follow these steps:

    Go to `Site administration > Users > Permissions > User policies` section. 

    1. Locate the field labeled **Maximum users per page**.
    2. Increase the number to a number that is higher than the total number of users in your Moodle environment.

- **Full name**: The field mapping uses the `firstName` and `lastName` fields because the API create request expects these parameters. However, the import response returns a `fullName` property, which is a combination of `firstName` and `lastName`. The import script splits the fullname field into firstName and lastName based on the first space. If this behavior does not meet your requirements, it can be adjusted by modifying the hardcoded mapping in the import script.

## Development resources

### API endpoints

The following endpoints are used by the connector

| Endpoint                     | HTTP Method | Description                      |
| ---------------------------- | ----------- | -------------------------------- |
| core_user_get_users_by_field | GET         | Retrieve single user information |
| core_user_search_identity    | GET         | Retrieve user information        |
| core_user_create_users       | POST        | Create user information          |
| core_user_update_users       | POST        | Update user information          |

### API documentation

The API documentation is accessible after authentication. Log in to your Moodle environment and navigate to:

https://<YourMoodleEnvironment>/admin/webservice/documentation.php

## Getting help

> [!TIP]
> _For more information on how to configure a HelloID PowerShell connector, please refer to our [documentation](https://docs.helloid.com/en/provisioning/target-systems/powershell-v2-target-systems.html) pages_.

## HelloID docs

The official HelloID documentation can be found at: https://docs.helloid.com/
